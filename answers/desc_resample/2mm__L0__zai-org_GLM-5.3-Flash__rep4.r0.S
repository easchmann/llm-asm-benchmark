# mm2 - 2mm kernel:
#   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
#   D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (with AVX2 vbroadcastsd reg form), no AVX-512, no external calls.

    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
mm2:
    push %rbp
    mov  %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $96, %rsp                 # locals

    # save arguments
    movsd %xmm0, 0(%rsp)           # alpha
    movsd %xmm1, 8(%rsp)           # beta
    mov   %rdi, 16(%rsp)           # ni
    mov   %rsi, 24(%rsp)           # nj
    mov   %rdx, 32(%rsp)           # nk
    mov   %rcx, 40(%rsp)           # nl
    mov 16(%rbp), %rax
    mov   %rax, 48(%rsp)           # tmp
    mov 24(%rbp), %rax
    mov   %rax, 56(%rsp)           # A
    mov 32(%rbp), %rax
    mov   %rax, 64(%rsp)           # B
    mov 40(%rbp), %rax
    mov   %rax, 72(%rsp)           # C
    mov 48(%rbp), %rax
    mov   %rax, 80(%rsp)           # D

############################################
# PART 1: tmp = alpha * A * B
############################################

    # stride for tmp rows and B rows (both nj columns): nj*8
    mov 24(%rsp), %r12
    shl $3, %r12                   # %r12 = nj*8

    # zero tmp (ni*nj*8 bytes)
    mov 16(%rsp), %rax
    imul %r12, %rax                # total bytes
    mov  %rax, %rcx                # count
    mov 48(%rsp), %r8              # tmp base
    vxorpd %ymm0, %ymm0, %ymm0
    xor  %eax, %eax
.Lz32:
    lea 32(%rax), %r11
    cmp  %rcx, %r11
    ja .Lz16
    vmovups %ymm0, (%r8,%rax)
    mov %r11, %rax
    jmp .Lz32
.Lz16:
    lea 16(%rax), %r11
    cmp  %rcx, %r11
    ja .Lz8
    vmovups %xmm0, (%r8,%rax)
    mov %r11, %rax
.Lz8:
    lea 8(%rax), %r11
    cmp  %rcx, %r11
    ja .Lzdone
    vmovsd %xmm0, (%r8,%rax)
    mov %r11, %rax
    jmp .Lz8
.Lzdone:

    # initialize main part-1 loops
    vbroadcastsd 0(%rsp), %ymm15   # alpha broadcast
    mov 32(%rsp), %rdx
    shl $3, %rdx                   # %rdx = strideA = nk*8
    mov 32(%rsp), %r13             # %r13 = k counter = nk
    mov 64(%rsp), %r14             # %r14 = B row k pointer
    mov 56(%rsp), %rcx             # %rcx = &A[i*nk + k], i=0, k=0

.Lp1k:                             # for each k (outer)
    mov %rcx, %r10                 # save &A[i=0][k]
    mov 16(%rsp), %rsi             # i counter = ni
    mov 48(%rsp), %r8              # tmp row pointer (row i=0)
.Lp1i:                             # for each row i
    vmovsd (%rcx), %xmm0           # A[i][k]
    vmulsd %xmm15, %xmm0, %xmm0    # alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm0
    xor %eax, %eax                 # byte offset in row
.Lp1j32:
    lea 32(%rax), %r11
    cmp %r12, %r11
    ja .Lp1j16
    vmovups (%r14,%rax), %ymm1     # B[k][j..j+3]
    vmulpd %ymm0, %ymm1, %ymm1
    vmovups (%r8,%rax), %ymm2      # tmp[i][j..j+3]
    vaddpd %ymm1, %ymm2, %ymm2
    vmovups %ymm2, (%r8,%rax)
    mov %r11, %rax
    jmp .Lp1j32
.Lp1j16:
    lea 16(%rax), %r11
    cmp %r12, %r11
    ja .Lp1j8
    vmovups (%r14,%rax), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vmovups (%r8,%rax), %xmm2
    vaddpd %xmm1, %xmm2, %xmm2
    vmovups %xmm2, (%r8,%rax)
    mov %r11, %rax
.Lp1j8:
    lea 8(%rax), %r11
    cmp %r12, %r11
    ja .Lp1jdone
    vmovsd (%r14,%rax), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r8,%rax), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r8,%rax)
    mov %r11, %rax
    jmp .Lp1j8
.Lp1jdone:
    add %rdx, %rcx                 # next A element (same k, next i)
    add %r12, %r8                  # next tmp row
    dec %rsi
    jne .Lp1i
    add %r12, %r14                 # next B row
    lea 8(%r10), %rcx              # &A[.., k+1] for i=0
    dec %r13
    jne .Lp1k

############################################
# PART 2: D = beta*D + tmp*C
############################################

    vbroadcastsd 8(%rsp), %ymm14   # beta broadcast
    mov 40(%rsp), %rdx
    shl $3, %rdx                   # %rdx = strideD = strideC = nl*8

    # scale D by beta (ni*nl*8 bytes)
    mov 16(%rsp), %rax
    imul %rdx, %rax                # total bytes
    mov  %rax, %rcx                # count
    mov 80(%rsp), %r8              # D base
    xor  %eax, %eax
.Ls32:
    lea 32(%rax), %r11
    cmp  %rcx, %r11
    ja .Ls16
    vmovups (%r8,%rax), %ymm1
    vmulpd %ymm14, %ymm1, %ymm1
    vmovups %ymm1, (%r8,%rax)
    mov %r11, %rax
    jmp .Ls32
.Ls16:
    lea 16(%rax), %r11
    cmp  %rcx, %r11
    ja .Ls8
    vmovups (%r8,%rax), %xmm1
    vmulpd %xmm14, %xmm1, %xmm1
    vmovups %xmm1, (%r8,%rax)
    mov %r11, %rax
.Ls8:
    lea 8(%rax), %r11
    cmp  %rcx, %r11
    ja .Lsdone
    vmovsd (%r8,%rax), %xmm1
    vmulsd %xmm14, %xmm1, %xmm1
    vmovsd %xmm1, (%r8,%rax)
    mov %r11, %rax
    jmp .Ls8
.Lsdone:

    # initialize main part-2 loops
    mov 24(%rsp), %r12
    shl $3, %r12                   # %r12 = strideTmp = nj*8
    mov 24(%rsp), %r13             # %r13 = k counter = nj
    mov 72(%rsp), %r14             # %r14 = C row k pointer
    mov 48(%rsp), %rcx             # %rcx = &tmp[i*nj + k], i=0, k=0

.Lp2k:                             # for each k (outer)
    mov %rcx, %r10                 # save &tmp[i=0][k]
    mov 16(%rsp), %rsi             # i counter = ni
    mov 80(%rsp), %r8              # D row pointer (row i=0)
.Lp2i:                             # for each row i
    vmovsd (%rcx), %xmm0           # tmp[i][k]
    vbroadcastsd %xmm0, %ymm0
    xor %eax, %eax                 # byte offset in row
.Lp2j32:
    lea 32(%rax), %r11
    cmp %rdx, %r11
    ja .Lp2j16
    vmovups (%r14,%rax), %ymm1     # C[k][j..j+3]
    vmulpd %ymm0, %ymm1, %ymm1
    vmovups (%r8,%rax), %ymm2      # D[i][j..j+3]
    vaddpd %ymm1, %ymm2, %ymm2
    vmovups %ymm2, (%r8,%rax)
    mov %r11, %rax
    jmp .Lp2j32
.Lp2j16:
    lea 16(%rax), %r11
    cmp %rdx, %r11
    ja .Lp2j8
    vmovups (%r14,%rax), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vmovups (%r8,%rax), %xmm2
    vaddpd %xmm1, %xmm2, %xmm2
    vmovups %xmm2, (%r8,%rax)
    mov %r11, %rax
.Lp2j8:
    lea 8(%rax), %r11
    cmp %rdx, %r11
    ja .Lp2jdone
    vmovsd (%r14,%rax), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r8,%rax), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r8,%rax)
    mov %r11, %rax
    jmp .Lp2j8
.Lp2jdone:
    add %r12, %rcx                 # next tmp element (same k, next i)
    add %rdx, %r8                  # next D row
    dec %rsi
    jne .Lp2i
    add %rdx, %r14                 # next C row
    lea 8(%r10), %rcx              # &tmp[.., k+1] for i=0
    dec %r13
    jne .Lp2k

    vzeroupper
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

    .size mm2, .-mm2
