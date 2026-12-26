# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# For each row i (0..n-1), for each column j (0..i):
#   dot = sum_{k=0..m-1} A[i*m+k] * A[j*m+k]
#   C[i*n+j] = alpha*dot + beta*C[i*n+j]

.globl syrk
.type syrk, @function

syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # Save args
    movq    %rdi, %r8        # n
    movq    %rsi, %r9        # m
    movq    %rdx, %r10       # C
    movq    %rcx, %r11       # A

    # Save alpha, beta (xmm0, xmm1) into memory on stack-safe regs
    # We'll use xmm registers directly, but need them across calls to nothing (no calls)
    # alpha in xmm0, beta in xmm1 - keep as is, broadcast later

    testq   %r8, %r8
    jle     .Ldone
    testq   %r9, %r9
    jle     .Ldone

    # broadcast alpha and beta to xmm2/xmm3 (we keep xmm0/xmm1 too, but let's use fixed regs)
    movsd   %xmm0, %xmm14    # alpha saved
    movsd   %xmm1, %xmm15    # beta saved

    xorq    %r12, %r12       # i = 0

.Lrow_loop:
    cmpq    %r8, %r12
    jge     .Ldone

    # rowA_i = A + i*m*8
    movq    %r12, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r13   # r13 = &A[i*m]

    # rowC_i = C + i*n*8
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r10,%rax,8), %rbp   # rbp = &C[i*n]

    xorq    %r14, %r14       # j = 0

.Lcol_loop:
    cmpq    %r12, %r14
    jg      .Lcol_done       # j > i -> done with this row

    # rowA_j = A + j*m*8
    movq    %r14, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r15   # r15 = &A[j*m]

    # compute dot product over k=0..m-1 of A[i*m+k]*A[j*m+k]
    xorq    %rcx, %rcx       # k = 0
    vxorpd  %ymm4, %ymm4, %ymm4   # accumulator vector (4 doubles)
    vxorpd  %xmm5, %xmm5, %xmm5   # scalar remainder accumulator

    movq    %r9, %rax
    movq    %rax, %rbx
    andq    $~3, %rbx        # rbx = m rounded down to multiple of 4

.Lk_vec_loop:
    cmpq    %rbx, %rcx
    jge     .Lk_vec_done
    vmovupd (%r13,%rcx,8), %ymm6
    vmovupd (%r15,%rcx,8), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    addq    $4, %rcx
    jmp     .Lk_vec_loop

.Lk_vec_done:
    # horizontal sum of ymm4 into xmm5
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovsd  %xmm4, %xmm5, %xmm5
    vmovapd %xmm4, %xmm5

.Lk_scalar_loop:
    cmpq    %r9, %rcx
    jge     .Lk_scalar_done
    vmovsd  (%r13,%rcx,8), %xmm6
    vmovsd  (%r15,%rcx,8), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %rcx
    jmp     .Lk_scalar_loop

.Lk_scalar_done:
    # dot product result in xmm5 (low double)
    # compute alpha*dot + beta*C[i*n+j]
    vmulsd  %xmm14, %xmm5, %xmm5     # alpha*dot

    movq    %r14, %rax
    leaq    (%rbp,%rax,8), %rax      # address of C[i*n+j]
    vmovsd  (%rax), %xmm6
    vmulsd  %xmm15, %xmm6, %xmm6     # beta*C[i][j]
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rax)

    incq    %r14
    jmp     .Lcol_loop

.Lcol_done:
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size syrk, .-syrk
