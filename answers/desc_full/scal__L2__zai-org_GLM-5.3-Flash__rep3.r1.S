    .text
    .globl  scal
    .type   scal, @function
# void scal(long n, double a, double *x)
#   rdi = n, xmm0 = a, rsi = x
#   x[i] *= a for i in [0, n)
scal:
    # Broadcast the scalar to all lanes of a YMM register.
    vbroadcastsd    %xmm0, %ymm1            # ymm1 = [a, a, a, a]

    # Number of elements that can be processed in blocks of 4.
    movq            %rdi, %rax              # rax = n
    andq            $-4, %rax               # rax = n & ~3  (multiple of 4)

    # Zero the index unconditionally BEFORE any branch, so the
    # tail loop also starts at element 0 when the vector loop
    # is skipped entirely (n < 4).
    xorl            %ecx, %ecx              # rcx = 0 (element index)
    testq           %rax, %rax
    jz              .Ltail

    # Main vectorized loop: 4 doubles per iteration.
.Lvec_loop:
    vmovupd         (%rsi,%rcx,8), %ymm0    # load x[i .. i+3]
    vmulpd          %ymm1, %ymm0, %ymm0     # multiply by a
    vmovupd         %ymm0, (%rsi,%rcx,8)    # store back
    addq            $4, %rcx
    cmpq            %rax, %rcx
    jb              .Lvec_loop

.Ltail:
    # Scalar loop for the remaining n % 4 elements.
    # Low 64-bit lane of xmm1 still holds a.
.Ltail_loop:
    cmpq            %rdi, %rcx
    jae             .Ldone
    vmulsd          (%rsi,%rcx,8), %xmm1, %xmm0
    vmovsd          %xmm0, (%rsi,%rcx,8)
    incq            %rcx
    jmp             .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal
