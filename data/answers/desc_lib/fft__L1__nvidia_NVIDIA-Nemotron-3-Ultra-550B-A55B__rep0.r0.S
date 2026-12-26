.section .text
.globl fft
.type fft, @function

fft:
    # Prologue: save callee-saved registers and align stack (7 pushes = 56 bytes, 16-byte aligned)
    pushq   %rbp
    pushq   %rbx
    pushq   %r10
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Handle n = 1 separately
    cmpq    $1, %rdi
    je      n_eq_1

    # Save arguments in preserved registers
    movq    %rdi, %r8          # n
    movq    %rsi, %r9          # tw_base
    movq    %rcx, %r10         # y_base
    movq    %rdx, %r11         # x_base

    # Compute log2(n)
    bsrq    %rdi, %rax
    movq    %rax, %r12         # log2n

    # Bit-reversal permutation copy from x (%r11) to y (%r10)
    xorq    %rcx, %rcx         # i = 0
    xorq    %rsi, %rsi         # i2 = i*2
    xorq    %rdi, %rdi         # rev2 = rev*2
    movq    %r8, %rax
    shrq    $1, %rax           # mask = n/2
    shlq    $1, %rax           # mask2 = mask*2
bitrev_loop:
    vmovupd (%r11, %rsi, 8), %xmm0
    vmovupd (%r10, %rdi, 8), %xmm0
    incq    %rcx
    cmpq    %r8, %rcx
    je      bitrev_done
    addq    $2, %rsi
    # Update rev2
    movq    %rax, %rdx
    testq   %rdi, %rdx
    jz      bitrev_update_done
bitrev_while:
    xorq    %rdi, %rdx
    shrq    $1, %rdx
    testq   %rdi, %rdx
    jnz     bitrev_while
bitrev_update_done:
    xorq    %rdi, %rdx
    jmp     bitrev_loop
bitrev_done:

    # FFT stages
    movq    $1, %r13           # stage = 1
stage_loop:
    cmpq    %r12, %r13
    jg      stage_done

    # m2 = 1 << (stage-1)
    movq    $1, %r14
    movq    %r13, %rcx
    decq    %rcx
    shlq    %cl, %r14          # %r14 = m2

    # tw_stride = n >> stage
    movq    %r8, %r15
    movq    %r13, %rcx
    shrq    %cl, %r15          # %r15 = tw_stride (complex count)

    # tw_stride_bytes = tw_stride * 16
    movq    %r15, %rbp
    shlq    $4, %rbp           # %rbp = tw_stride_bytes

    cmpq    $1, %r13
    je      stage1

    # ---------- Vectorized stages (stage >= 2) ----------
    xorq    %rbx, %rbx         # block_start = 0
block_loop_ge2:
    cmpq    %r8, %rbx
    jge     stage_next

    xorq    %rdi, %rdi         # k = 0
inner_loop_ge2:
    cmpq    %r14, %rdi
    jge     block_next_ge2

    # u_ptr = y_base + (block_start + k) * 16
    leaq    (%rbx, %rdi), %rax
    shlq    $4, %rax
    addq    %r10, %rax

    # v_ptr = y_base + (block_start + m2 + k) * 16
    leaq    (%rbx, %r14, 1), %rcx
    addq    %rdi, %rcx
    shlq    $4, %rcx
    addq    %r10, %rcx

    # w_ptr0 = tw_base + k * tw_stride_bytes
    movq    %rdi, %rdx
    imulq   %rbp, %rdx
    addq    %r9, %rdx

    # Load U, V
    vmovupd (%rax), %ymm0
    vmovupd (%rcx), %ymm1

    # Load W: two 128-bit loads
    vmovupd (%rdx), %xmm2
    vmovupd %rbp(%rdx), %xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm2

    # Butterfly computation
    vshufpd $0x00, %ymm1, %ymm1, %ymm3   # V_re
    vshufpd $0x55, %ymm1, %ymm1, %ymm4   # V_im
    vshufpd $0x00, %ymm2, %ymm2, %ymm5   # W_re
    vshufpd $0x55, %ymm2, %ymm2, %ymm6   # W_im

    vmulpd  %ymm3, %ymm5, %ymm7
    vmulpd  %ymm4, %ymm6, %ymm8
    vsubpd  %ymm8, %ymm7, %ymm7          # T_re

    vmulpd  %ymm3, %ymm6, %ymm8
    vmulpd  %ymm4, %ymm5, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm8          # T_im

    vunpcklpd %ymm7, %ymm8, %ymm9        # T = [t0_re, t0_im, t1_re, t1_im]

    vaddpd  %ymm0, %ymm9, %ymm10         # U_new
    vsubpd  %ymm9, %ymm0, %ymm11         # V_new

    vmovupd %ymm10, (%rax)
    vmovupd %ymm11, (%rcx)

    addq    $2, %rdi
    jmp     inner_loop_ge2

block_next_ge2:
    addq    %r14, %rbx
    addq    %r14, %rbx
    jmp     block_loop_ge2

# ---------- Stage 1 (scalar) ----------
stage1:
    xorq    %rbx, %rbx
stage1_loop:
    cmpq    %r8, %rbx
    jge     stage_next

    movq    %rbx, %rax
    shlq    $4, %rax
    addq    %r10, %rax
    leaq    16(%rax), %rcx

    vmovupd (%rax), %xmm0
    vmovupd (%rcx), %xmm1
    vmovapd %xmm0, %xmm2
    vaddpd  %xmm1, %xmm0, %xmm0
    vsubpd  %xmm1, %xmm2, %xmm2
    vmovupd %xmm0, (%rax)
    vmovupd %xmm2, (%rcx)

    addq    $2, %rbx
    jmp     stage1_loop

stage_next:
    incq    %r13
    jmp     stage_loop

stage_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r10
    popq    %rbx
    popq    %rbp
    ret

# ---------- n = 1 ----------
n_eq_1:
    vmovsd  (%rdx), %xmm0
    vmovsd  %xmm0, (%rcx)
    vmovsd  8(%rdx), %xmm0
    vmovsd  %xmm0, 8(%rcx)
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r10
    popq    %rbx
    popq    %rbp
    ret

.size fft, .-fft
