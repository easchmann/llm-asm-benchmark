        .text
        .globl  popcount
        .type   popcount, @function
popcount:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        movq    %rcx, %r13          # r13 = &counts[0]
        movq    %rsi, %r12          # r12 = &a[0]
        movq    %rdi, %rbx          # rbx = n

        # acc_lo = 0x0101010101010101, acc_hi = same
        movabsq $0x0101010101010101, %rax
        vmovq   %rax, %xmm6
        vmovqd  %xmm6, %esi        # dummy to keep encoding simple
        # xmm6 = zero_lut_lanes initial accumulators (2 qwords each)
        # Actually build:
        #   ymm7 = LUT base: 0x5555555555555555
        movabsq $0x5555555555555555, %rax
        vmovq   %rax, %xmm7
        # ymm3 = LUT mask: 0x0F0F0F0F0F0F0F0F
        movabsq $0x0F0F0F0F0F0F0F0F, %rax
        vmovq   %rax, %xmm3
        # ymm2 = 0x3333333333333333
        movabsq $0x3333333333333333, %rax
        vmovq   %rax, %xmm2

        # Build lookup table in YMM4/YMM5 using PSHUFB on 32-bit nibbles
        # PSHUFB approach for byte-level lookup in 0..255:
        # For popcount per byte, use standard SWAR: (x & M) + ((x >> 1) & M) etc.
        # Easier: use vpclmulqdq + prefix sums? For 64-bit popcount:
        # use vpshufb nibble lookup per byte.

        # Build LUT[16] = byte popcounts for nibbles 0..15
        # LUT = [0,1,1,2,1,2,2,3, 1,2,2,3,2,3,3,4]
        vmovdqa .LC_LUT(%rip), %ymm4   # lookup table (8 bytes LUT in low 16 bytes)
        vpxor   %ymm5, %ymm5, %ymm5    # zero

        movq    %rbx, %rdi          # loop counter
        shrq    $2, %rdi            # main loop: 4 elements
        testq   %rdi, %rdi
        jz      .Ltail3

.Lloop4:
        movdqu  0(%r12), %xmm0
        movdqu  16(%r12), %xmm1

        # --- popcount of 2 qwords in xmm0, 2 qwords in xmm1 ---
        # Split nibbles and look up
        %macro  POPCNT_XMM 2
        vpsllq  $4, %2, %3
        vpand   .LC_M4(%rip), %3, %3
        vpand   .LC_M4(%rip), %2, %2
        vpsllq  $4, %3, %3
        vpand   .LC_M4(%rip), %3, %3
        %endmacro

        # Do it per qword manually with PMOVZX
        # Use PMOVZXBD-like: pshufb can't easily do this across 8 bytes.
        # Simpler approach: SWAR byte/word popcount.
        # Let's use: q = x; q = q - ((q>>1)&M1); q = (q&M2)+((q>>2)&M2);
        #            q = (q + (q>>4)) & M4; then sum bytes with mpaddb.

        # We'll compute popcount for 2 qwords in xmm0 into xmm0 (as bytes summed)
        call    .Lpop2q_w           # but we can't call; inline.

        # Actually we must inline; expand here.

        # --- Popcount of 4 qwords (xmm0 and xmm1) ---
        vmovdqa %xmm0, %xmm8        # save
        vmovdqa %xmm1, %xmm9        # save

        # Compute popcount for qwords in xmm0
        vpsrlq  $1, %xmm0, %xmm10
        vpand   .LC_M1(%rip), %xmm10, %xmm10
        vpsubq  %xmm10, %xmm0, %xmm0
        vpsrlq  $2, %xmm0, %xmm11
        vpand   .LC_M2(%rip), %xmm11, %xmm11
        vpand   .LC_M2(%rip), %xmm0, %xmm0
        vpaddq  %xmm11, %xmm0, %xmm0
        vpsrlq  $4, %xmm0, %xmm12
        vpaddq  %xmm12, %xmm0, %xmm0
        vpand   .LC_M4(%rip), %xmm0, %xmm0   # each byte has popcount of nibble*2? no
        # bytes now have popcount of 2-nibble byte? Let's do properly:
        # after add q>>4 and mask 0x0F: each byte = popcount of that byte.
        # Then sum bytes per qword using PSADBW.

        # Popcount for qwords in xmm9 (saved xmm1)
        vpsrlq  $1, %xmm9, %xmm10
        vpand   .LC_M1(%rip), %xmm10, %xmm10
        vpsubq  %xmm10, %xmm9, %xmm9
        vpsrlq  $2, %xmm9, %xmm11
        vpand   .LC_M2(%rip), %xmm11, %xmm11
        vpand   .LC_M2(%rip), %xmm9, %xmm9
        vpaddq  %xmm11, %xmm9, %xmm9
        vpsrlq  $4, %xmm9, %xmm12
        vpaddq  %xmm12, %xmm9, %xmm9
        vpand   .LC_M4(%rip), %xmm9, %xmm9

        # Sum bytes: psadbw against zero
        vpxor   %xmm13, %xmm13, %xmm13
        vpsadbw %xmm13, %xmm0, %xmm0   # xmm0 = [pc(a0), 0, pc(a1), 0]  in qwords
        vpsadbw %xmm13, %xmm9, %xmm9   # xmm9 = [pc(a2), 0, pc(a3), 0]

        # Store
        vmovq   %xmm0, 0(%r13)
        vpextrq $1, %xmm0, 8(%r13)
        vmovq   %xmm9, 16(%r13)
        vpextrq $1, %xmm9, 24(%r13)

        addq    $32, %r12
        addq    $32, %r13
        decq    %rdi
        jnz     .Lloop4

.Ltail3:
        movq    %rbx, %rdi
        andq    $3, %rdi
        jz      .Ldone

.Ltail_loop:
        movq    0(%r12), %rax
        call    .Lpop64              # popcount(rax) -> rax
        movq    %rax, 0(%r13)
        addq    $8, %r12
        addq    $8, %r13
        decq    %rdi
        jnz     .Ltail_loop

.Ldone:
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        # --- popcount of 64-bit value in %rax, result -> %rax ---
.Lpop64:
        movq    %rax, %rdx
        shrq    $1, %rdx
        movabsq $0x5555555555555555, %rcx
        andq    %rcx, %rdx
        subq    %rdx, %rax
        movq    %rax, %rdx
        shrq    $2, %rdx
        movabsq $0x3333333333333333, %rcx
        andq    %rcx, %rdx
        andq    %rcx, %rax
        addq    %rdx, %rax
        movq    %rax, %rdx
        shrq    $4, %rdx
        addq    %rdx, %rax
        movabsq $0x0F0F0F0F0F0F0F0F, %rcx
        andq    %rcx, %rax
        movq    %rax, %rdx
        shrq    $8, %rdx
        addq    %rdx, %rax
        movq    %rax, %rdx
        shrq    $16, %rdx
        addq    %rdx, %rax
        movq    %rax, %rdx
        shrq    $32, %rdx
        addq    %rdx, %rax
        movzbl  %al, %eax
        ret

        .section .rodata
        .align 32
.LC_M1:
        .quad   0x5555555555555555, 0x5555555555555555
.LC_M2:
        .quad   0x3333333333333333, 0x3333333333333333
.LC_M4:
        .quad   0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
.LC_LUT:
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
