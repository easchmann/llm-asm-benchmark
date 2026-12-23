        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        # rdi = n, rsi = L, rdx = x, rcx = y
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %r8             # r8 = n
        xorq    %r12, %r12            # r12 = i

.Lrow:
        # len = i+1
        leaq    1(%r12), %r10         # r10 = len

        vxorpd  %xmm0, %xmm0, %xmm0   # scalar accumulator

        # scalar pointer setup for base scalar loop
        movq    %rsi, %r11            # L pointer
        movq    %rdx, %r13            # x pointer

        # how many 8-wide chunks?
        movq    %r10, %r9
        shrq    $3, %r9
        je      .Ltail7

        # initialize 4 ymm accumulators
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        movq    %r11, %r13            # reuse r13 as x pointer for vector loop
.Lloop8:
        vmovupd (%r11), %ymm0
        vmovupd 32(%r11), %ymm1
        vmovupd (%r13), %ymm2
        vmovupd 32(%r13), %ymm3
        vmulpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5
        addq    $64, %r11
        addq    $64, %r13
        decq    %r9
        jnz     .Lloop8

        # reduce ymm4 + ymm5 into xmm0 lane 0
        vaddpd  %ymm5, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm0

.Ltail7:
        # scalar tail: remaining up to 7 elements
        movq    %r10, %r9
        andq    $7, %r9
        jz      .Lstore

.Lscalar:
        vmovsd  (%r11), %xmm1
        vmovsd  (%r13), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r11
        addq    $8, %r13
        decq    %r9
        jnz     .Lscalar

.Lstore:
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rcx
        movq    %r8, %rax
        shlq    $3, %rax              # n*8
        addq    %rax, %rsi            # L -> next row
        incq    %r12
        cmpq    %r8, %r12
        jl      .Lrow

.Ldone:
        popq    %r14
        popq    %r13
        popq    %r12
        vzeroupper
        ret

        .size   trmv, .-trmv
