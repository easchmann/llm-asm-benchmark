        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        pushq   %r12

        # Args: rdi = n, rsi = L, rdx = x, rcx = y
        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdi, %r8              # r8 = n
        xorq    %r12, %r12             # r12 = i

.Lrow:
        # len = i + 1 (number of elements in this row of the lower triangle)
        movq    %r12, %r10
        incq    %r10                   # r10 = len

        vxorpd  %ymm0, %ymm0, %ymm0   # accumulator 0
        vxorpd  %ymm1, %ymm1, %ymm1   # accumulator 1

        # 8-wide loop over the row
        movq    %r10, %r9
        shrq    $3, %r9                # r9 = len / 8
        movq    %rsi, %r11             # L pointer for inner loop
        movq    %rdx, %rdi             # x pointer for inner loop
        testq   %r9, %r9
        je      .Ltail

.Lloop8:
        vmovupd (%r11), %ymm2
        vmovupd 32(%r11), %ymm3
        vmovupd (%rdi), %ymm4
        vmovupd 32(%rdi), %ymm5
        vmulpd  %ymm2, %ymm4, %ymm2
        vmulpd  %ymm3, %ymm5, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %r11
        addq    $64, %rdi
        decq    %r9
        jnz     .Lloop8

        # Fold the two accumulators together into xmm0 lane 0 later
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0

.Ltail:
        # Remaining 1..7 elements
        movq    %r10, %r9
        andq    $7, %r9
        jz      .Lstore

.Ltail1:
        vmovsd  (%r11), %xmm2
        vmovsd  (%rdi), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %r11
        addq    $8, %rdi
        decq    %r9
        jnz     .Ltail1

.Lstore:
        vmovsd  %xmm0, (%rcx)

        # Advance to the next row
        addq    $1, %r12               # i++
        movq    %r8, %rax
        shlq    $3, %rax               # n * 8
        addq    %rax, %rsi             # L advances one row
        addq    $8, %rcx               # y advances one element
        cmpq    %r8, %r12
        jl      .Lrow

.Ldone:
        popq    %r12
        vzeroupper
        ret

        .size   trmv, .-trmv
