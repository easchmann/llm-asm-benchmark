    .text
    .globl axpy
    .type  axpy, @function

# void axpy(long n, double a, const double *x, double *y)
# System V AMD64: rdi = n, xmm0 = a, rsi = x, rdx = y
axpy:
    # Broadcast scalar multiplier a into all lanes of ymm1
    vbroadcastsd    %xmm0, %ymm1

    # rcx = n - (n % 4) : number of elements handled by the vector loop
    # r8  = n % 4       : number of elements for the scalar tail loop
    mov             %rdi, %r8
    and             $3, %r8
    mov             %rdi, %rcx
    sub             %r8, %rcx
    test            %rcx, %rcx
    je              .Lscalar

    # Vector loop: 4 doubles per iteration (unaligned loads/stores)
.Lvecloop:
    vmovupd         (%rsi), %ymm0
    vmulpd          %ymm1, %ymm0, %ymm0
    vaddpd          (%rdx), %ymm0, %ymm0
    vmovupd         %ymm0, (%rdx)
    addq            $32, %rsi
    addq            $32, %rdx
    subq            $4, %rcx
    jne             .Lvecloop

.Lscalar:
    # Scalar tail loop for the remaining n % 4 elements
    test            %r8, %r8
    je              .Ldone
.Lsclloop:
    vmovsd          (%rsi), %xmm0
    vmulsd          %xmm1, %xmm0, %xmm0
    vaddsd          (%rdx), %xmm0, %xmm0
    vmovsd          %xmm0, (%rdx)
    addq            $8, %rsi
    addq            $8, %rdx
    decl            %r8d
    jne             .Lsclloop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
