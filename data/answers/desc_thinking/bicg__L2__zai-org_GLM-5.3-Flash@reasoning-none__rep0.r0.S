# -----------------------------------------------------------------------------
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   A : n x m matrix, row-major, element (i,j) at A[i*m + j]
#   s : m doubles,  s[j] = sum_i A(i,j)*r[i]        (s = A^T r)
#   q : n doubles,  q[i] = sum_j A(i,j)*p[j]        (q = A p)
#
# Strategy (single traversal of A):
#   - zero s[0..m-1]
#   - for every row i:
#        q[i] = dot(row_i , p)
#        s    = s + r[i] * row_i
#
# GNU assembler, AT&T syntax, System V AMD64, Linux.
# Uses AVX (256-bit) plus 128-bit/scalar tails.  No AVX-512, no FMA.
# -----------------------------------------------------------------------------
    .text
    .p2align 4
    .globl bicg
    .type  bicg, @function

bicg:
    # save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # 7th argument (r) is the first stack argument:
    # entry: [rsp]=ret-addr, [rsp+8]=r ; after 6 pushes it is at 56(%rsp)
    mov  56(%rsp), %rbp          # %rbp = r

    mov  %rdi, %rbx              # %rbx = m
    mov  %rdx, %r12              # %r12 = A (advanced row by row)
    mov  %rcx, %r13              # %r13 = s
    mov  %r8,  %r14              # %r14 = q
    mov  %r9,  %r15              # %r15 = p
    # %rsi = n : row loop counter

    # ------------------------- zero s[0..m-1] -------------------------
    vxorpd %ymm0, %ymm0, %ymm0
    mov  %r13, %rax              # walking pointer into s
    mov  %rbx, %rdx              # remaining element count
.Lzero4:
    cmp  $4, %rdx
    jb   .Lzero1
    vmovupd %ymm0, (%rax)
    add  $32, %rax
    sub  $4, %rdx
    jmp  .Lzero4
.Lzero1:
    test %rdx, %rdx
    jz   .Lrowchk
    vmovsd %xmm0, (%rax)
    add  $8, %rax
    dec  %rdx
    jnz  .Lzero1

    # ------------------------- main row loop --------------------------
.Lrowchk:
    test %rsi, %rsi              # n == 0 ?
    jz   .Ldone
.Lrow:
    vbroadcastsd (%rbp), %ymm8   # ymm8 = r[i] in all four lanes

    vxorpd %ymm0, %ymm0, %ymm0   # q accumulator (block stream A)
    vxorpd %ymm7, %ymm7, %ymm7   # q accumulator (block stream B)
    vxorpd %xmm6, %xmm6, %xmm6   # q tail accumulator (2 lanes)

    mov  %r15, %r9               # cursor into p
    mov  %r13, %r11              # cursor into s
    mov  %rbx, %rdx              # row elements still to process

    .p2align 4
.Lin8:
    cmp  $8, %rdx
    jb   .Lin4
    vmovupd (%r12), %ymm1
    vmovupd 32(%r12), %ymm5
    vmulpd  (%r9), %ymm1, %ymm2      # A_row * p
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  32(%r9), %ymm5, %ymm2
    vaddpd  %ymm2, %ymm7, %ymm7
    vmulpd  %ymm8, %ymm1, %ymm3      # r[i] * A_row
    vaddpd  (%r11), %ymm3, %ymm3     # += s
    vmovupd %ymm3, (%r11)
    vmulpd  %ymm8, %ymm5, %ymm4
    vaddpd  32(%r11), %ymm4, %ymm4
    vmovupd %ymm4, 32(%r11)
    add  $64, %r12
    add  $64, %r9
    add  $64, %r11
    sub  $8, %rdx
    jmp  .Lin8

    .p2align 4
.Lin4:
    cmp  $4, %rdx
    jb   .Lin2
    vmovupd (%r12), %ymm1
    vmulpd  (%r9), %ymm1, %ymm2      # A_row * p
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm1, %ymm3      # r[i] * A_row
    vaddpd  (%r11), %ymm3, %ymm3
    vmovupd %ymm3, (%r11)
    add  $32, %r12
    add  $32, %r9
    add  $32, %r11
    sub  $4, %rdx
    jmp  .Lin4

.Lin2:
    cmp  $2, %rdx
    jb   .Lin1
    vmovupd (%r12), %xmm1
    vmulpd  (%r9), %xmm1, %xmm2
    vaddpd  %xmm2, %xmm6, %xmm6
    vmulpd  %xmm8, %xmm1, %xmm3
    vaddpd  (%r11), %xmm3, %xmm3
    vmovupd %xmm3, (%r11)
    add  $16, %r12
    add  $16, %r9
    add  $16, %r11
    sub  $2, %rdx

.Lin1:
    test %rdx, %rdx
    jz   .Lhsum
    .p2align 4
.Lin1loop:
    vmovsd  (%r12), %xmm1
    vmulsd  (%r9), %xmm1, %xmm2      # A * p
    vaddsd  %xmm2, %xmm6, %xmm6
    vmulsd  %xmm8, %xmm1, %xmm3      # r[i] * A
    vaddsd  (%r11), %xmm3, %xmm3
    vmovsd  %xmm3, (%r11)
    add  $8, %r12
    add  $8, %r9
    add  $8, %r11
    dec  %rdx
    jnz  .Lin1loop

    # ------------- horizontal reduction -> q[i]; next row -------------
.Lhsum:
    vextractf128 $0x1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vextractf128 $0x1, %ymm7, %xmm2
    vaddpd  %xmm2, %xmm7, %xmm7
    vaddpd  %xmm7, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0      # both lanes = full 8-block sum
    vhaddpd %xmm6, %xmm6, %xmm6      # both lanes = tail sum
    vaddsd  %xmm6, %xmm0, %xmm0      # q[i] = main + tail
    vmovsd  %xmm0, (%r14)            # store q[i]
    add  $8, %r14
    add  $8, %rbp                    # advance to r[i+1]
    dec  %rsi
    jnz  .Lrow

.Ldone:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
