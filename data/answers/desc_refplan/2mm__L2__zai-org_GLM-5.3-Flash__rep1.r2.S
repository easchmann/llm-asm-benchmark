# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
# D = alpha*A*B*C + beta*D, tmp = alpha*A*B (scratch)
# GNU assembler, AT&T syntax, System V x86-64, AVX (no AVX-512)

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # stack args: B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
    mov 56(%rsp), %r10      # r10 = B
    mov 64(%rsp), %r11      # r11 = C
    mov 72(%rsp), %r12      # r12 = D
    push %rdi               # save ni on the stack (rsp is now 8 lower)

    vxorps %ymm4, %ymm4, %ymm4      # ymm4 = zero (for clearing tmp rows)

# -------------------------------------------------------------------
# Phase 1: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
# rbx = i counter, rbp = k counter, rax = j counter
# r14 = ptr to A (row-start per i, +8 per k)
# r13 = ptr into row i of tmp (+8*nj per i)
# r15 = ptr to row k of B (+8*nj per k)
# r9 = nj & -4, rdi = nj, rsi = 8*nj, rdx = nk
# xmm0 = alpha
# -------------------------------------------------------------------
    mov %r9, %r14           # r14 = A
    mov %r8, %r13           # r13 = tmp row 0 (r8 keeps tmp base for phase 2)
    mov %rdi, %rbx          # rbx = ni
    mov %rsi, %rdi          # rdi = nj
    mov %rsi, %r9
    and $-4, %r9            # r9 = nj & -4
    shl $3, %rsi            # rsi = 8*nj (row stride of tmp and B)

.Li1:
    mov %r10, %r15          # r15 = B row 0
    mov %rdx, %rbp          # rbp = nk
    # zero row i of tmp
    xor %eax, %eax
.Lzv:
    cmp %r9, %rax
    jae .Lzs
    vmovupd %ymm4, (%r13,%rax,8)
    add $4, %rax
    jmp .Lzv
.Lzs:
    cmp %rdi, %rax
    jae .Lzdone
    vmovsd %xmm4, (%r13,%rax,8)
    inc %rax
    jmp .Lzs
.Lzdone:
.Lk:
    vmulsd (%r14), %xmm0, %xmm2     # s = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2       # ymm2 = {s,s,s,s}
    xor %eax, %eax
.Ljv:
    cmp %r9, %rax
    jae .Ljs
    vmovupd (%r13,%rax,8), %ymm5
    vmulpd (%r15,%rax,8), %ymm2, %ymm3
    vaddpd %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    add $4, %rax
    jmp .Ljv
.Ljs:
    cmp %rdi, %rax
    jae .Ljdone
    vmovsd (%r13,%rax,8), %xmm5
    vmulsd (%r15,%rax,8), %xmm2, %xmm3
    vaddsd %xmm3, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    inc %rax
    jmp .Ljs
.Ljdone:
    add $8, %r14            # next A element (A[i][k+1])
    add %rsi, %r15          # next B row
    dec %rbp
    jnz .Lk
    # r14 has advanced 8*nk in total => A row i+1
    # r13 has advanced nj*8 inside the j-loop => nothing extra needed
    add %rsi, %r13          # next tmp row
    dec %rbx
    jnz .Li1

# -------------------------------------------------------------------
# Phase 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]
# rbx = i counter, rbp = j counter, rax = l counter / scratch
# r13 = ptr to tmp[i][j] (starts at tmp base, +8 per j)
# r14 = ptr to row i of D (+8*nl per i)
# r15 = ptr to row j of C (+8*nl per j)
# r9 = nl & -4, rdi = nl, rsi = 8*nl, rdx = nj
# xmm1 = beta, ymm3 = beta broadcast, ymm2 = tmp element broadcast
# -------------------------------------------------------------------
    pop %rbx                # rbx = ni (saved at entry)
    mov %r12, %r14          # r14 = D base
    mov %r8, %r13           # r13 = tmp base
    mov %rdi, %rdx          # rdx = nj
    mov %rcx, %rsi
    shl $3, %rsi            # rsi = 8*nl (row stride of C and D)
    mov %rcx, %r9
    and $-4, %r9            # r9 = nl & -4
    mov %rcx, %rdi          # rdi = nl
    vbroadcastsd %xmm1, %ymm3       # ymm3 = {beta,beta,beta,beta}

.Li2:
    # D row *= beta
    xor %eax, %eax
.Lsv:
    cmp %r9, %rax
    jae .Lss
    vmovupd (%r14,%rax,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    add $4, %rax
    jmp .Lsv
.Lss:
    cmp %rdi, %rax
    jae .Lsdone
    vmovsd (%r14,%rax,8), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5
    vmovsd %xmm5, (%r14,%rax,8)
    inc %rax
    jmp .Lss
.Lsdone:
    mov %r11, %r15          # r15 = C row 0
    mov %rdx, %rbp          # rbp = nj
.Lj2:
    vbroadcastsd (%r13), %ymm2      # ymm2 = {tmp[i][j],...}
    xor %eax, %eax
.Llv:
    cmp %r9, %rax
    jae .Lls
    vmovupd (%r14,%rax,8), %ymm5
    vmulpd (%r15,%rax,8), %ymm2, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    add $4, %rax
    jmp .Llv
.Lls:
    cmp %rdi, %rax
    jae .Lldone
    vmovsd (%r14,%rax,8), %xmm5
    vmulsd (%r15,%rax,8), %xmm2, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r14,%rax,8)
    inc %rax
    jmp .Lls
.Lldone:
    add %rsi, %r15          # next C row
    add $8, %r13            # next tmp element (r13 ends at tmp row i + 8*nj)
    dec %rbp
    jnz .Lj2
    # r13 has advanced 8*nj over the j-loop => already points at tmp row i+1
    add %rsi, %r14          # next D row (+= 8*nl)
    dec %rbx
    jnz .Li2

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    vzeroupper
    ret
    .size mm2, .-mm2
