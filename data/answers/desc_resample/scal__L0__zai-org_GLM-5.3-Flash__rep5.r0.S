# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi

    .text
    .globl scal
    .type scal, @function
scal:
    # Broadcast the scalar multiplier to all 4 lanes of the vector.
    vbroadcastsd    %xmm0, %ymm0

    # Split n into a vector part (multiple of 4) and a scalar remainder.
    movq            %rdi, %rax          # rax = n
    andq            $3, %rax            # rax = n % 4  (tail count)
    movq            %rdi, %r8
    subq            %rax, %r8           # r8 = n - (n % 4) (vector count)

    testq           %r8, %r8
    je              .Ltail

.Lvec_loop:
    vmulpd          (%rsi), %ymm0, %ymm1    # ymm1 = a * x[i..i+3]
    vmovupd         %ymm1, (%rsi)           # store back in place
    addq            $32, %rsi
    subq            $4, %r8
    jne             .Lvec_loop

.Ltail:
    testq           %rax, %rax
    je              .Ldone

.Lscalar_loop:
    vmulsd          (%rsi), %xmm0, %xmm1    # xmm1 = a * x[i]
    vmovsd          %xmm1, (%rsi)
    addq            $8, %rsi
    decq            %rax
    jne             .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
