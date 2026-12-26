	.text
	.globl trmv
	.type trmv, @function

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14          # r14 = n
    testq   %r14, %r14
    je      .Lend

    movq    %rdi, %r15
    salq    $3, %r15            # r15 = n * 8 (row stride in bytes)

    decq    %r14                # r14 = n - 1

.Louter_loop:
    movq    %r14, %rdi          # rdi = i
    incq    %rdi                # rdi = i + 1 = len

    movq    %r14, %r10          # r10 = i
    imulq   %r15, %r10          # r10 = i * (n * 8)
    leaq    (%rsi, %r10), %r12  # r12 = &L[i*n]

    movq    %rdx, %r11          # r11 = &x[0]

    # Initialize accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    cmpq    $8, %rdi            # Compare len with 8
    jb      .Lscalar_only

.Lvector_part:
    movq    %rdi, %r10          # r10 = len
    shrq    $3, %r10            # r10 = len / 8
    andq    $7, %rdi            # rdi = len % 8

    # Unroll by 2 vectors (16 elements)
    cmpq    $2, %r10
    jl      .Lvec_single_or_none

.Lvec_loop:
    vmovupd %ymm2, (%r12)
    vmovupd %ymm4, 16(%r12)
    vmovupd %ymm3, (%r11)
    vmovupd %ymm5, 16(%r11)

    vmulpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm4, %ymm4

    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm1, %ymm1

    addq    $32, %r12
    addq    $32, %r11
    subq    $2, %r10
    cmpq    $2, %r10
    jae     .Lvec_loop

.Lvec_single_or_none:
    testq   %r10, %r10
    je      .Lscalar_remainder

    vmovupd %ymm2, (%r12)
    vmovupd %ymm3, (%r11)
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $16, %r12
    addq    $16, %r11

.Lscalar_remainder:
    testq   %rdi, %rdi
    je      .Lhoriz_sum

.Lscalar_loop:
    movsd   %xmm1, (%r12)
    movsd   %xmm2, (%r11)
    mulsd   %xmm2, %xmm1
    # Add scalar result (xmm1) to ymm0
    vinsertf128 $1, %ymm0, %xmm0, %ymm3
    movq      %r13, %r13    # dummy to keep register usage clear, but let's use vaddpd properly
    # Actually, let's do this:
    # xmm0 holds low part of ymm0
    # We need to add xmm1 to ymm0
    # Extract low 128 of ymm0 into xmm0
    vextractf128 $0, %ymm0, %xmm0
    vaddpd   %xmm1, %xmm0, %xmm0
    vinsertf128 $0, %ymm0, %xmm0, %ymm0
    # Now ymm0 has updated low 128, but high 128 is lost from the insert?
    # vinsertf128 $0 replaces low 128 of dest (ymm0) with source (xmm0), keeping high 128 of dest?
    # No, vinsertf128 $0, dest, src, dest -> dest[127:0] = src, dest[255:128] = dest[255:128]
    # So ymm0 high part is preserved. This works.
    addq    $8, %r12
    addq    $8, %r11
    decq    %rdi
    jnz     .Lscalar_loop

.Lhoriz_sum:
    # Sum ymm0 and ymm1 into a single xmm value
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vextractf128 $0, %ymm0, %xmm0
    vaddpd  %xmm1, %xmm0, %xmm0

    # Horizontal sum within xmm0
    vpermilpd $5, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Store result
    movq    %r14, %rax
    salq    $3, %rax
    movsd   %xmm0, (%rcx, %rax)

    decq    %r14
    js      .Lend
    jmp     .Louter_loop

.Lscalar_only:
    # Handle case where len < 8
    vxorpd  %xmm0, %xmm0, %xmm0

.Lscalar_only_loop:
    testq   %rdi, %rdi
    je      .Lstore_scalar

    movsd   %xmm1, (%r12)
    movsd   %xmm2, (%r11)
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r12
    addq    $8, %r11
    decq    %rdi
    jmp     .Lscalar_only_loop

.Lstore_scalar:
    movq    %r14, %rax
    salq    $3, %rax
    movsd   %xmm0, (%rcx, %rax)

    decq    %r14
    js      .Lend
    jmp     .Louter_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmv, .-trmv
