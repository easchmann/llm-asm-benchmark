# atax.S
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# SysV AMD64 calling convention:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

    .globl atax
    .text
atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # m
    mov %rsi, %r13      # n
    mov %rdx, %r14      # A
    mov %rcx, %r15      # x
    mov %r8,  %rbx      # y
    mov %r9,  %rbp      # tmp

    # ---- zero y[0..n-1] ----
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
.Lzero_loop:
    cmp %r13, %rax
    jge .Lzero_done
    mov %r13, %r10
    sub %rax, %r10
    cmp $4, %r10
    jl .Lzero_scalar
    vmovupd %ymm0, (%rbx,%rax,8)
    add $4, %rax
    jmp .Lzero_loop
.Lzero_scalar:
    vmovsd %xmm0, (%rbx,%rax,8)
    inc %rax
    jmp .Lzero_loop
.Lzero_done:

    xor %rax, %rax           # i = 0
.Louter_loop:
    cmp %r12, %rax
    jge .Louter_done

    # row pointer = A + i*n*8
    mov %rax, %r9
    imul %r13, %r9            # r9 = i*n
    lea (%r14,%r9,8), %r10     # r10 = row pointer

    # ---- tmp[i] = sum_j A[i][j]*x[j] ----
    vxorpd %ymm1, %ymm1, %ymm1
    xor %rcx, %rcx
.Lsum_loop:
    mov %r13, %r9
    sub %rcx, %r9
    cmp $4, %r9
    jl .Lsum_scalar_prep
    vmovupd (%r10,%rcx,8), %ymm2
    vmovupd (%r15,%rcx,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add $4, %rcx
    jmp .Lsum_loop
.Lsum_scalar_prep:
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
.Lsum_scalar_loop:
    cmp %r13, %rcx
    jge .Lsum_done
    vmovsd (%r10,%rcx,8), %xmm2
    vmovsd (%r15,%rcx,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    inc %rcx
    jmp .Lsum_scalar_loop
.Lsum_done:
    vmovsd %xmm1, (%rbp,%rax,8)   # tmp[i] = sum

    # broadcast tmp[i] into ymm5
    vbroadcastsd (%rbp,%rax,8), %ymm5

    # ---- y[j] += A[i][j] * tmp[i] ----
    xor %rcx, %rcx
.Lupdate_loop:
    mov %r13, %r9
    sub %rcx, %r9
    cmp $4, %r9
    jl .Lupdate_scalar
    vmovupd (%r10,%rcx,8), %ymm2
    vmovupd (%rbx,%rcx,8), %ymm3
    vmulpd %ymm5, %ymm2, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rcx,8)
    add $4, %rcx
    jmp .Lupdate_loop
.Lupdate_scalar:
    cmp %r13, %rcx
    jge .Lupdate_done
    vmovsd (%r10,%rcx,8), %xmm2
    vmovsd (%rbx,%rcx,8), %xmm3
    vmulsd %xmm5, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx,%rcx,8)
    inc %rcx
    jmp .Lupdate_scalar
.Lupdate_done:

    inc %rax
    jmp .Louter_loop
.Louter_done:

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
