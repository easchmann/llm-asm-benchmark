# mm2.S — GNU assembler, AT&T syntax, x86-64 System V
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
#
# Register usage:
#   rbx = nj                r12 = row counter (i)
#   rbp = nk                r13 = tmp row pointer
#   r9  = nl (phase 2)      r14 = A row ptr (p1) / D row ptr (p2)
#   r15 = B base (p1) / C base (p2)
#   r10 = B row ptr (p1) / C column-chunk ptr (p2)
#   r11 = byte offset in row
#   xmm2 = alpha scalar (p1) / beta scalar (p2)
#   ymm0..ymm3 scratch, ymm4 = beta broadcast (p2)
#
# Stack slots (after sub $64): 0:alpha 8:beta 16:D 24:C 32:tmp 40:ni 48:nk 56:nl

    .text
    .globl mm2
    .type mm2, @function
    .p2align 4
mm2:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # stack arguments (after 6 pushes): B at 56(%rsp), C at 64, D at 72
    mov 56(%rsp), %r15          # B base
    mov 64(%rsp), %r10          # C base
    mov 72(%rsp), %r11          # D base

    sub $64, %rsp
    vmovsd %xmm0, (%rsp)        # alpha
    vmovsd %xmm1, 8(%rsp)       # beta
    mov %r11, 16(%rsp)          # D
    mov %r10, 24(%rsp)          # C
    mov %r8, 32(%rsp)           # tmp
    mov %rdi, %r12              # ni (row counter)
    mov %rdi, 40(%rsp)          # ni
    mov %rdx, %rbp              # nk
    mov %rdx, 48(%rsp)          # nk
    mov %rcx, 56(%rsp)          # nl
    mov %rsi, %rbx              # nj
    mov %r8, %r13               # tmp row pointer
    mov %r9, %r14               # A row pointer
    vmovsd (%rsp), %xmm2        # alpha scalar
    mov %rbx, %rdx
    shl $3, %rdx                # rdx = nj*8 (B/tmp row stride in bytes)
    vxorpd %ymm3, %ymm3, %ymm3  # zero vector

/* ---------------- phase 1: tmp = alpha * A * B ---------------- */
.L1row:
    # zero the tmp row (vector chunks)
    mov %rbx, %rcx
    shr $2, %rcx
    xor %r11, %r11
    test %rcx, %rcx
    jz .Lztail
.Lzvec:
    vmovupd %ymm3, (%r13,%r11)
    add $32, %r11
    dec %rcx
    jnz .Lzvec
.Lztail:
    # zero scalar tail
    mov %rbx, %rcx
    and $3, %ecx
    jz .L1kinit
.Lztlp:
    movq $0, (%r13,%r11)
    add $8, %r11
    dec %ecx
    jnz .Lztlp

.L1kinit:
    mov %rbp, %rax              # k count
    xor %esi, %esi              # k index
    mov %r15, %r10              # B row pointer
    test %rax, %rax
    jz .L1next
.L1k:
    vmulsd (%r14,%rsi,8), %xmm2, %xmm1   # a = alpha * A[i][k]
    vbroadcastsd %xmm1, %ymm0
    # vector part over j
    mov %rbx, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    jz .L1jt
.L1jv:
    vmovupd (%r13,%r11), %ymm1
    vfmadd231pd (%r10,%r11), %ymm0, %ymm1   # tmp += a * B[k][j..]
    vmovupd %ymm1, (%r13,%r11)
    add $32, %r11
    dec %rcx
    jnz .L1jv
.L1jt:
    # scalar tail over j
    mov %rbx, %r11
    and $-4, %r11d
    shl $3, %r11
    mov %rbx, %rcx
    and $3, %ecx
    jz .L1kn
.L1jtl:
    vmulsd (%r10,%r11), %xmm1, %xmm4        # a * B[k][j]
    vaddsd (%r13,%r11), %xmm4, %xmm4        # + tmp[i][j]
    vmovsd %xmm4, (%r13,%r11)
    add $8, %r11
    dec %ecx
    jnz .L1jtl
.L1kn:
    add %rdx, %r10              # next B row
    inc %rsi
    dec %rax
    jnz .L1k
.L1next:
    lea (%r13,%rdx), %r13       # tmp row += nj
    lea (%r14,%rbp,8), %r14     # A row += nk
    dec %r12
    jnz .L1row

/* ---------------- phase 2: D = beta*D + tmp*C ---------------- */
    vmovsd 8(%rsp), %xmm2       # beta scalar
    vbroadcastsd %xmm2, %ymm4   # beta broadcast
    mov 56(%rsp), %r9           # nl
    mov 48(%rsp), %rbp          # nk
    mov 40(%rsp), %r12          # ni
    mov 32(%rsp), %r13          # tmp row pointer
    mov 16(%rsp), %r14          # D row pointer
    mov 24(%rsp), %r15          # C base
    mov %r9, %rdx
    shl $3, %rdx                # rdx = nl*8 (C/D row stride in bytes)

.L2row:
    # vector chunks over j
    mov %r9, %rcx
    shr $2, %rcx
    xor %r11, %r11
    test %rcx, %rcx
    jz .L2jt
.L2jv:
    vmovupd (%r14,%r11), %ymm0
    vmulpd %ymm4, %ymm0, %ymm0              # acc = beta * D[i][j..]
    mov %rbp, %rax              # k count
    xor %esi, %esi              # k index
    lea (%r15,%r11), %r10       # C column-chunk pointer
    test %rax, %rax
    jz .L2store
.L2k:
    vbroadcastsd (%r13,%rsi,8), %ymm1       # tmp[i][k]
    vfmadd231pd (%r10), %ymm1, %ymm0        # acc += tmp[i][k] * C[k][j..]
    add %rdx, %r10
    inc %rsi
    dec %rax
    jnz .L2k
.L2store:
    vmovupd %ymm0, (%r14,%r11)
    add $32, %r11
    dec %rcx
    jnz .L2jv
.L2jt:
    # scalar tail over j
    mov %r9, %rcx
    and $3, %ecx
    jz .L2next
    mov %r9, %rdi
    and $-4, %edi
    shl $3, %rdi                # byte offset of first tail column
.L2sc:
    vmovsd (%r14,%rdi), %xmm0
    vmulsd %xmm2, %xmm0, %xmm0              # beta * D[i][j]
    mov %rbp, %rax
    xor %esi, %esi
    mov %r15, %r10
    test %rax, %rax
    jz .L2scst
.L2ks:
    vmovsd (%r13,%rsi,8), %xmm1             # tmp[i][k]
    vmulsd (%r10,%rdi), %xmm1, %xmm1        # * C[k][j]
    vaddsd %xmm1, %xmm0, %xmm0
    add %rdx, %r10
    inc %rsi
    dec %rax
    jnz .L2ks
.L2scst:
    vmovsd %xmm0, (%r14,%rdi)
    add $8, %rdi
    dec %ecx
    jnz .L2sc
.L2next:
    lea (%r13,%rbx,8), %r13     # tmp row += nj
    add %rdx, %r14              # D row += nl
    dec %r12
    jnz .L2row

    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size mm2, . - mm2
