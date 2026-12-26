.section .text
.globl fft
.type fft, @function

fft:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi=n, rsi=tw, rdx=x, rcx=y
    cmpq    $1, %rdi
    je      n_eq_1

    movq    %rdi, %r8          # n
    movq    %rsi, %r9          # tw_base
    movq    %rdx, %r11         # x_base
    movq    %rcx, %r10         # y_base

    # Compute log2(n)
    bsrq    %rdi, %rax
    movq    %rax, %r12         # log2n

    # Bit-reversal permutation copy from x (%r11) to y (%r10)
    xorq    %rbx, %rbx         # i = 0
    xorq    %rcx, %rcx         # rev = 0
bitrev_loop:
    # copy complex i from x to y at rev
    movq    %rbx, %rax
    shlq    $4, %rax           # i*16
    movq    %rcx, %rdx
    shlq    $4, %rdx           # rev*16
    vmovupd (%r11, %rax), %xmm0
    vmovupd %xmm0, (%r10, %rdx)

    incq    %rbx
    cmpq    %r8, %rbx
    je      bitrev_done

    # update rev for next i (corrected algorithm)
    movq    %r8, %rax
    shrq    $1, %rax           # mask = n/2 in %rax
    testq   %rcx, %rax
    jz      bitrev_xor_done
bitrev_while:
    xorq    %rax, %rcx         # rev ^= mask
    shrq    $1, %rax           # mask >>= 1
    testq   %rcx, %rax
    jnz     bitrev_while
bitrev_xor_done:
    xorq    %rax, %rcx         # rev ^= mask
    jmp     bitrev_loop
bitrev_done:

    # FFT stages
    movq    $1, %r13           # stage = 1
stage_loop:
    cmpq    %r12, %r13
    jg      stage_done

    # m2 = 1 << (stage-1)
    movq    %r13, %rcx
    decq    %rcx
    movq    $1, %r14
    shlq    %cl, %r14          # %r14 = m2

    # tw_stride = n >> stage
    movq    %r8, %r15
    movq    %r13, %rcx
    shrq    %cl, %r15          # %r15 = tw_stride (complex count)

    xorq    %rbx, %rbx         # block_start = 0
block_loop:
    cmpq    %r8, %rbx
    jge     stage_next

    xorq    %rcx, %rcx         # k = 0
inner_loop:
    cmpq    %r14, %rcx
    jge     block_next

    # u_ptr = y_base + (block_start + k) * 16
    leaq    (%rbx, %rcx), %rax
    shlq    $4, %rax
    addq    %r10, %rax

    # v_ptr = y_base + (block_start + m2 + k) * 16
    leaq    (%rbx, %r14, 1), %rdx
    addq    %rcx, %rdx
    shlq    $4, %rdx
    addq    %r10, %rdx

    # w_ptr = tw_base + (k * tw_stride) * 16
    movq    %rcx, %rsi
    imulq   %r15, %rsi
    shlq    $4, %rsi
    addq    %r9, %rsi

    # Load u, v, w
    vmovupd (%rax), %xmm0      # u = [u_re, u_im]
    vmovupd (%rdx), %xmm1      # v = [v_re, v_im]
    vmovupd (%rsi), %xmm2      # w = [w_re, w_im]

    # Extract imaginary parts by swapping the two doubles in each register
    vpermilpd $1, %xmm1, %xmm4   # %xmm4 = [v_im, v_re]
    vpermilpd $1, %xmm2, %xmm6   # %xmm6 = [w_im, w_re]
    vpermilpd $1, %xmm0, %xmm10  # %xmm10 = [u_im, u_re]

    # Now low 64 bits hold:
    # %xmm1: v_re, %xmm2: w_re, %xmm4: v_im, %xmm6: w_im, %xmm0: u_re, %xmm10: u_im

    # Complex multiply t = v * w
    vmulsd  %xmm2, %xmm1, %xmm7       # v_re * w_re
    vmulsd  %xmm6, %xmm4, %xmm8       # v_im * w_im
    vsubsd  %xmm8, %xmm7, %xmm7       # t_re = v_re*w_re - v_im*w_im

    vmulsd  %xmm6, %xmm1, %xmm8       # v_re * w_im
    vmulsd  %xmm2, %xmm4, %xmm9       # v_im * w_re
    vaddsd  %xmm9, %xmm8, %xmm8       # t_im = v_re*w_im + v_im*w_re

    # u + t and u - t
    vaddsd  %xmm7, %xmm0, %xmm11      # u_re + t_re
    vaddsd  %xmm8, %xmm10, %xmm12     # u_im + t_im
    vsubsd  %xmm7, %xmm0, %xmm13      # u_re - t_re
    vsubsd  %xmm8, %xmm10, %xmm14     # u_im - t_im

    # Combine into complex numbers
    vunpcklpd %xmm12, %xmm11, %xmm0   # u_new = [u_re+t_re, u_im+t_im]
    vunpcklpd %xmm14, %xmm13, %xmm1   # v_new = [u_re-t_re, u_im-t_im]

    # Store results
    vmovupd %xmm0, (%rax)
    vmovupd %xmm1, (%rdx)

    addq    $1, %rcx
    jmp     inner_loop

block_next:
    addq    %r14, %rbx
    addq    %r14, %rbx
    jmp     block_loop

stage_next:
    incq    %r13
    jmp     stage_loop

stage_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# n = 1
n_eq_1:
    vmovsd  (%rdx), %xmm0
    vmovsd  %xmm0, (%rcx)
    vmovsd  8(%rdx), %xmm0
    vmovsd  %xmm0, 8(%rcx)
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size fft, .-fft
