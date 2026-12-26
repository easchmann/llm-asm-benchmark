# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi
# Uses AVX/AVX2: processes 4 doubles per iteration with ymm,
# remaining 0..3 elements with scalar SSE-domain AVX mulsd.

    .text
    .globl scal
    .type scal, @function
scal:
    # Broadcast scalar a to all lanes of a ymm register.
    vbroadcastsd    %xmm0, %ymm1        # ymm1 = {a, a, a, a}

    # Save arguments in callee-saved-safe scratch registers.
    movq            %rdi, %r8           # r8 = n
    movq            %rsi, %r9           # r9 = x (base pointer)

    # rem = n & 3 (number of leftover elements)
    movq            %r8, %rcx
    andq            $3, %rcx

    # vec_elems = n - rem (multiple of 4 processed by the vector loop)
    movq            %r8, %rdx
    subq            %rcx, %rdx
    testq           %rdx, %rdx
    je              .Ltail

    # Vector loop: 4 doubles at a time, unaligned loads/stores.
    xorl            %eax, %eax
.Lvec_loop:
    vmovupd         (%r9,%rax,8), %ymm2
    vmulpd          %ymm1, %ymm2, %ymm2
    vmovupd         %ymm2, (%r9,%rax,8)
    addq            $4, %rax
    cmpq            %rdx, %rax
    jb              .Lvec_loop

.Ltail:
    # Scalar loop for the remaining rem elements, starting at index rdx.
    testq           %rcx, %rcx
    je              .Ldone
    movq            %rdx, %rax          # element index
.Ltail_loop:
    vmovsd          (%r9,%rax,8), %xmm2
    vmulsd          %xmm1, %xmm2, %xmm2 # low 64 bits of ymm1 is a
    vmovsd          %xmm2, (%r9,%rax,8)
    incq            %rax
    decq            %rcx
    jne             .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
