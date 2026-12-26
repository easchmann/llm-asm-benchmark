.section .text
.globl gemm
.type gemm, @function
gemm:
.cfi_startproc
    # Prologue: Save callee-saved registers (RBX, R12-R15, RBP)
    # We omit standard frame pointer (RBP) to use it for B_base.
    pushq   %rbx
    .cfi_offset rbx, -8
    pushq   %r12
    .cfi_offset r12, -16
    pushq   %r13
    .cfi_offset r13, -24
    pushq   %r14
    .cfi_offset r14, -32
    pushq   %r15
    .cfi_offset r15, -40

    # Load 8th argument (B) from stack.
    # Stack layout after 5 pushes: [RSP] = RBX, +8=R12, +16=R13, +24=R14, +32=R15, +40=RetAddr, +48=Arg B
    movq    48(%rsp), %rbp        # %rbp = B_base

    # Argument mapping (System V AMD64 ABI):
    # %rdi = ni, %rsi = nj, %rdx = nk
    # %xmm0 = alpha, %xmm1 = beta
    # %r8 = C, %r9 = A
    # %rbp = B (loaded above)

    # Assign callee-saved registers for invariant bases/limits
    movq    %rdi, %r12            # %r12 = ni (limit)
    movq    %rsi, %r13            # %r13 = nj (limit)
    movq    %rdx, %r14            # %r14 = nk (limit)
    movq    %r8,  %r15            # %r15 = C_base
    movq    %r9,  %rbx            # %rbx = A_base

    # Broadcast alpha and beta to YMM0, YMM1
    vbroadcastsd    %xmm0, %ymm0          # %ymm0 = alpha
    vbroadcastsd    %xmm1, %ymm1          # %ymm1 = beta

    # Precompute strides in bytes (elements * 8)
    movq    %r13, %r8
    shlq    $3, %r8                     # %r8 = nj_bytes
    movq    %r14, %r9
    shlq    $3, %r9                     # %r9 = nk_bytes

    # Initialize row pointers for current i
    movq    %r15, %r10                  # %r10 = C_row_ptr = C_base
    movq    %rbx, %r11                  # %r11 = A_row_ptr = A_base

    xorq    %rcx, %rcx                  # %rcx = i = 0

.i_loop:
    cmpq    %r12, %rcx
    jge     .end_i

    xorq    %rax, %rax                  # %rax = j_offset (bytes)

    # ---------------------------------------------------------
    # Main Vector Loop: Process 2 blocks (32 doubles = 256 bytes) per iteration
    # Uses YMM3-YMM10 for accumulators (8 regs), YMM11-YMM14 for B loads.
    # ---------------------------------------------------------
.j_main_loop:
    leaq    256(%rax), %rdi
    cmpq    %r8, %rdi
    jg      .j_main_done

    # Load C Block 0 (4 YMMs) and Block 1 (4 YMMs), multiply by Beta
    vmovupd (%r10,%rax), %ymm3
    vmovupd 32(%r10,%rax), %ymm4
    vmovupd 64(%r10,%rax), %ymm5
    vmovupd 96(%r10,%rax), %ymm6
    vmovupd 128(%r10,%rax), %ymm7
    vmovupd 160(%r10,%rax), %ymm8
    vmovupd 192(%r10,%rax), %ymm9
    vmovupd 224(%r10,%rax), %ymm10

    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm6, %ymm6
    vmulpd  %ymm1, %ymm7, %ymm7
    vmulpd  %ymm1, %ymm8, %ymm8
    vmulpd  %ymm1, %ymm9, %ymm9
    vmulpd  %ymm1, %ymm10, %ymm10

    # K-loop
    xorq    %rdx, %rdx                  # %rdx = k = 0
    movq    %rbp, %rsi                  # %rsi = B_row_ptr = B_base

.k_loop_main:
    cmpq    %r14, %rdx
    jge     .k_loop_main_end

    # Load A_ik, broadcast, scale by Alpha -> %ymm2
    vbroadcastsd  (%r11,%rdx,8), %ymm2
    vmulpd        %ymm0, %ymm2, %ymm2

    # Load B Block 0 (4 YMMs)
    vmovupd (%rsi,%rax), %ymm11
    vmovupd 32(%rsi,%rax), %ymm12
    vmovupd 64(%rsi,%rax), %ymm13
    vmovupd 96(%rsi,%rax), %ymm14

    # FMA: Acc += Alpha*A_ik * B  (vfmadd132pd: dest = src1*src2 + dest)
    vfmadd132pd   %ymm11, %ymm2, %ymm3
    vfmadd132pd   %ymm12, %ymm2, %ymm4
    vfmadd132pd   %ymm13, %ymm2, %ymm5
    vfmadd132pd   %ymm14, %ymm2, %ymm6

    # Load B Block 1 (4 YMMs)
    vmovupd 128(%rsi,%rax), %ymm11
    vmovupd 160(%rsi,%rax), %ymm12
    vmovupd 192(%rsi,%rax), %ymm13
    vmovupd 224(%rsi,%rax), %ymm14

    # FMA Block 1
    vfmadd132pd   %ymm11, %ymm2, %ymm7
    vfmadd132pd   %ymm12, %ymm2, %ymm8
    vfmadd132pd   %ymm13, %ymm2, %ymm9
    vfmadd132pd   %ymm14, %ymm2, %ymm10

    incq    %rdx
    addq    %r8, %rsi                 # B_row_ptr += nj_bytes
    jmp     .k_loop_main

.k_loop_main_end:
    # Store Block 0
    vmovupd %ymm3, (%r10,%rax)
    vmovupd %ymm4, 32(%r10,%rax)
    vmovupd %ymm5, 64(%r10,%rax)
    vmovupd %ymm6, 96(%r10,%rax)
    # Store Block 1
    vmovupd %ymm7, 128(%r10,%rax)
    vmovupd %ymm8, 160(%r10,%rax)
    vmovupd %ymm9, 192(%r10,%rax)
    vmovupd %ymm10, 224(%r10,%rax)

    addq    $256, %rax
    jmp     .j_main_loop

.j_main_done:

    # ---------------------------------------------------------
    # Single Block Loop: Process 1 block (16 doubles = 128 bytes)
    # ---------------------------------------------------------
.j_single_loop:
    leaq    128(%rax), %rdi
    cmpq    %r8, %rdi
    jg      .j_single_done

    vmovupd (%r10,%rax), %ymm3
    vmovupd 32(%r10,%rax), %ymm4
    vmovupd 64(%r10,%rax), %ymm5
    vmovupd 96(%r10,%rax), %ymm6

    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm6, %ymm6

    xorq    %rdx, %rdx
    movq    %rbp, %rsi

.k_loop_single:
    cmpq    %r14, %rdx
    jge     .k_loop_single_end

    vbroadcastsd  (%r11,%rdx,8), %ymm2
    vmulpd        %ymm0, %ymm2, %ymm2

    vmovupd (%rsi,%rax), %ymm11
    vmovupd 32(%rsi,%rax), %ymm12
    vmovupd 64(%rsi,%rax), %ymm13
    vmovupd 96(%rsi,%rax), %ymm14

    vfmadd132pd   %ymm11, %ymm2, %ymm3
    vfmadd132pd   %ymm12, %ymm2, %ymm4
    vfmadd132pd   %ymm13, %ymm2, %ymm5
    vfmadd132pd   %ymm14, %ymm2, %ymm6

    incq    %rdx
    addq    %r8, %rsi
    jmp     .k_loop_single

.k_loop_single_end:
    vmovupd %ymm3, (%r10,%rax)
    vmovupd %ymm4, 32(%r10,%rax)
    vmovupd %ymm5, 64(%r10,%rax)
    vmovupd %ymm6, 96(%r10,%rax)

    addq    $128, %rax
    jmp     .j_single_loop

.j_single_done:

    # ---------------------------------------------------------
    # Scalar Remainder Loop (handles last 1-7 doubles)
    # ---------------------------------------------------------
.j_scalar_loop:
    cmpq    %r8, %rax
    jge     .j_scalar_done

    # Load C_ij, scale by Beta
    movsd   (%r10,%rax), %xmm3
    mulsd   %xmm1, %xmm3

    xorq    %rdx, %rdx
    leaq    (%rbp,%rax), %rsi         # B_row_ptr for this j

.k_loop_scalar:
    cmpq    %r14, %rdx
    jge     .k_loop_scalar_end

    # Alpha * A_ik
    movsd   (%r11,%rdx,8), %xmm2
    mulsd   %xmm0, %xmm2

    # B_kj
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm2              # xmm2 = Alpha * A_ik * B_kj
    addsd   %xmm2, %xmm3              # Accumulate

    addq    %r8, %rsi                 # Next row of B
    incq    %rdx
    jmp     .k_loop_scalar

.k_loop_scalar_end:
    movsd   %xmm3, (%r10,%rax)

    addq    $8, %rax
    jmp     .j_scalar_loop

.j_scalar_done:

    # Next row i
    incq    %rcx
    addq    %r8, %r10                 # C_row_ptr += nj_bytes
    addq    %r9, %r11                 # A_row_ptr += nk_bytes
    jmp     .i_loop

.end_i:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.cfi_endproc
.size gemm, .-gemm
