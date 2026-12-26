.text
.globl prefix_sum
.type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# RDI = n, RSI = a, RDX = out

.cfi_startproc
prefix_sum:
    # Prologue: save callee-saved registers
    pushq %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset %rbp, -24
    pushq %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    pushq %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    # Save arguments to callee-saved registers
    movq %rdi, %r12   # n
    movq %rsi, %r13   # a
    movq %rdx, %r14   # out

    # --- CPUID Check for AVX2 ---
    # Check Leaf 1: OSXSAVE (ECX bit 27) and AVX (ECX bit 28)
    movl $1, %eax
    cpuid
    testl $(1<<27 | 1<<28), %ecx
    jz .L_no_avx2

    # Check XCR0: XMM (bit 1) and YMM (bit 2) state enabled
    xgetbv
    andl $6, %eax
    cmpl $6, %eax
    jne .L_no_avx2

    # Check Leaf 7: AVX2 (EBX bit 5)
    movl $7, %eax
    xorl %ecx, %ecx
    cpuid
    testl $(1<<5), %ebx
    jz .L_no_avx2

    # AVX2 Supported
    movq %r12, %rdi
    movq %r13, %rsi
    movq %r14, %rdx
    cmpq $16, %rdi
    jl .L_scalar_loop
    jmp .L_avx2_main

.L_no_avx2:
    # Fallback to scalar (SSE2 horizontal 64-bit ops are inefficient without constants)
    movq %r12, %rdi
    movq %r13, %rsi
    movq %r14, %rdx
    jmp .L_scalar_loop

# ---------------------------------------------------------
# Scalar Loop (Cleanup & Fallback)
# ---------------------------------------------------------
.L_scalar_loop:
    xorq %rax, %rax       # i = 0
    xorq %rcx, %rcx       # s = 0
    testq %rdi, %rdi
    jle .L_epilogue
.L_scalar_loop_body:
    movq (%rsi,%rax,8), %r8
    addq %r8, %rcx
    movq %rcx, (%rdx,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jne .L_scalar_loop_body

# ---------------------------------------------------------
# Epilogue / Return
# ---------------------------------------------------------
.L_epilogue:
    # Restore callee-saved registers
    popq %r15
    .cfi_def_cfa_offset 48
    popq %r14
    .cfi_def_cfa_offset 40
    popq %r13
    .cfi_def_cfa_offset 32
    popq %r12
    .cfi_def_cfa_offset 24
    popq %rbp
    .cfi_def_cfa_offset 16
    popq %rbx
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc

# ---------------------------------------------------------
# AVX2 Main Loop (Processes 16 elements / 4 YMM vectors per iteration)
# ---------------------------------------------------------
.section .rodata.avx2_const,"a",@progbits
.align 32
.L_vpermd_mask1:        # Shift right 1 qword (2 dwords), zero fill low
    .long 0, 0, 0, 1, 2, 3, 4, 5
.L_vpermd_mask2:        # Shift right 2 qwords (4 dwords), zero fill low
    .long 0, 0, 0, 0, 0, 1, 2, 3
.L_vpermd_mask_valid:   # Valid dwords after shift (zero low dword)
    .long 0, -1, -1, -1, -1, -1, -1, -1
.L_vpbroadcast_zero:    # Zero for vpbroadcastq (not strictly needed but safe)
    .quad 0

.text
.L_avx2_main:
    # Registers:
    # r12 = n, r13 = a, r14 = out
    # r15 = running sum (scalar)
    # rax = index i
    # ymm0..ymm3 = data vectors
    # ymm4 = broadcast running sum
    # ymm5 = mask1, ymm6 = mask2, ymm7 = mask_valid
    # ymm8..ymm11 = temp scan vectors

    movq %r12, %rcx     # n
    movq %r13, %rsi     # a
    movq %r14, %rdx     # out
    xorq %r15, %r15     # s = 0
    xorq %rax, %rax     # i = 0

    # Load constants
    vmovdqa .L_vpermd_mask1(%rip), %ymm5
    vmovdqa .L_vpermd_mask2(%rip), %ymm6
    vmovdqa .L_vpermd_mask_valid(%rip), %ymm7

    # Main loop: while (i + 16 <= n)
    movq %rcx, %rbx
    subq $15, %rbx      # rbx = n - 15
    jle .L_avx2_tail_setup

    .p2align 4
.L_avx2_loop:
    # --- Vector 0 ---
    vmovdqu (%rsi,%rax,8), %ymm0
    vpbroadcastq %r15, %ymm4
    vpaddq %ymm4, %ymm0, %ymm0

    # Inclusive Scan ymm0 (4 elements)
    vmovdqa %ymm0, %ymm8
    vpermd %ymm5, %ymm8, %ymm8      # Shift right 1 qword
    vpand %ymm7, %ymm8, %ymm8       # Zero low qword
    vpaddq %ymm8, %ymm0, %ymm0

    vmovdqa %ymm0, %ymm8
    vpermd %ymm6, %ymm8, %ymm8      # Shift right 2 qwords
    vpand %ymm7, %ymm8, %ymm8       # Zero low qword
    vpaddq %ymm8, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%rax,8)

    # Extract last element (index 3) for next broadcast
    vextracti128 $1, %ymm0, %xmm8   # High 128 bits (elements 2,3)
    vpextrq $1, %xmm8, %r15         # Element 3 (high qword of high 128)

    # --- Vector 1 ---
    vmovdqu 32(%rsi,%rax,8), %ymm1
    vpbroadcastq %r15, %ymm4
    vpaddq %ymm4, %ymm1, %ymm1

    vmovdqa %ymm1, %ymm9
    vpermd %ymm5, %ymm9, %ymm9
    vpand %ymm7, %ymm9, %ymm9
    vpaddq %ymm9, %ymm1, %ymm1

    vmovdqa %ymm1, %ymm9
    vpermd %ymm6, %ymm9, %ymm9
    vpand %ymm7, %ymm9, %ymm9
    vpaddq %ymm9, %ymm1, %ymm1

    vmovdqu %ymm1, 32(%rdx,%rax,8)

    vextracti128 $1, %ymm1, %xmm9
    vpextrq $1, %xmm9, %r15

    # --- Vector 2 ---
    vmovdqu 64(%rsi,%rax,8), %ymm2
    vpbroadcastq %r15, %ymm4
    vpaddq %ymm4, %ymm2, %ymm2

    vmovdqa %ymm2, %ymm10
    vpermd %ymm5, %ymm10, %ymm10
    vpand %ymm7, %ymm10, %ymm10
    vpaddq %ymm10, %ymm2, %ymm2

    vmovdqa %ymm2, %ymm10
    vpermd %ymm6, %ymm10, %ymm10
    vpand %ymm7, %ymm10, %ymm10
    vpaddq %ymm10, %ymm2, %ymm2

    vmovdqu %ymm2, 64(%rdx,%rax,8)

    vextracti128 $1, %ymm2, %xmm10
    vpextrq $1, %xmm10, %r15

    # --- Vector 3 ---
    vmovdqu 96(%rsi,%rax,8), %ymm3
    vpbroadcastq %r15, %ymm4
    vpaddq %ymm4, %ymm3, %ymm3

    vmovdqa %ymm3, %ymm11
    vpermd %ymm5, %ymm11, %ymm11
    vpand %ymm7, %ymm11, %ymm11
    vpaddq %ymm11, %ymm3, %ymm3

    vmovdqa %ymm3, %ymm11
    vpermd %ymm6, %ymm11, %ymm11
    vpand %ymm7, %ymm11, %ymm11
    vpaddq %ymm11, %ymm3, %ymm3

    vmovdqu %ymm3, 96(%rdx,%rax,8)

    vextracti128 $1, %ymm3, %xmm11
    vpextrq $1, %xmm11, %r15

    # Loop increment
    addq $16, %rax
    cmpq %rax, %rbx
    jge .L_avx2_loop

.L_avx2_tail_setup:
    # Process remaining elements (n - i < 16) using scalar loop
    # rsi, rdx, r15 (sum), rax (i), rcx (n) are live
    movq %rcx, %rdi     # n
    subq %rax, %rdi     # remaining count
    lea (%rsi,%rax,8), %rsi
    lea (%rdx,%rax,8), %rdx
    testq %rdi, %rdi
    jg .L_scalar_loop_body
    jmp .L_epilogue

.size prefix_sum, .-prefix_sum
