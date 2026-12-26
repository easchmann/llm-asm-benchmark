.section .rodata
.align 16
const_0p5:        .double 0.5
const_neg_0p1:    .double -0.1
abs_mask:         .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   xmm0 = tiny (double)
    #   rdx = shock (long*)

    # Save tiny in xmm1
    movapd  %xmm0, %xmm1

    # Load constants
    movsd   const_0p5(%rip), %xmm0          # 0.5
    movsd   const_neg_0p1(%rip), %xmm15     # -0.1

    # Initialize pointers
    mov     %rdx, %r11                      # shock output pointer
    lea     168(%rsi), %r10                 # pointer to cell 2 (i+2 for i=0)

    # Load cell -1 (base = rsi)
    mov     %rsi, %r8
    movsd   (%r8), %xmm2                    # rho
    maxsd   %xmm1, %xmm2                    # max(rho, tiny)
    movsd   32(%r8), %xmm3                  # p
    movsd   40(%r8), %xmm4                  # gamma
    mulsd   %xmm3, %xmm4                    # gamma * p
    divsd   %xmm2, %xmm4                    # (gamma*p)/max
    sqrtsd  %xmm4, %xmm4                    # c
    movsd   %xmm3, %xmm5                    # p_im1
    movsd   %xmm4, %xmm6                    # c_im1
    movsd   8(%r8), %xmm7                   # u_im1

    # Load cell 0 (base = rsi+56)
    lea     56(%rsi), %r8
    movsd   (%r8), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   32(%r8), %xmm3
    movsd   40(%r8), %xmm4
    mulsd   %xmm3, %xmm4
    divsd   %xmm2, %xmm4
    sqrtsd  %xmm4, %xmm4
    movsd   %xmm3, %xmm8                    # p_i
    movsd   %xmm4, %xmm9                    # c_i
    movsd   8(%r8), %xmm10                  # u_i

    # Load cell 1 (base = rsi+112)
    lea     112(%rsi), %r8
    movsd   (%r8), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   32(%r8), %xmm3
    movsd   40(%r8), %xmm4
    mulsd   %xmm3, %xmm4
    divsd   %xmm2, %xmm4
    sqrtsd  %xmm4, %xmm4
    movsd   %xmm3, %xmm11                   # p_ip1
    movsd   %xmm4, %xmm12                   # c_ip1
    movsd   8(%r8), %xmm13                  # u_ip1

    # Loop counter
    mov     %rdi, %rcx
    test    %rcx, %rcx
    jz      .end_loop

.loop:
    # pmin = min(p_im1, p_i, p_ip1)
    movapd  %xmm5, %xmm2
    minsd   %xmm8, %xmm2
    minsd   %xmm11, %xmm2                   # pmin in xmm2

    # cmin = min(c_im1, c_i, c_ip1)
    movapd  %xmm6, %xmm3
    minsd   %xmm9, %xmm3
    minsd   %xmm12, %xmm3                   # cmin in xmm3

    # div = 0.5 * (u_ip1 - u_im1)
    movapd  %xmm13, %xmm4
    subsd   %xmm7, %xmm4
    mulsd   %xmm0, %xmm4                    # div in xmm4

    # grad = |0.5 * (p_ip1 - p_im1)|
    movapd  %xmm11, %xmm14
    subsd   %xmm5, %xmm14
    mulsd   %xmm0, %xmm14
    andpd   abs_mask(%rip), %xmm14          # grad in xmm14

    # Condition 1: grad >= 0.5 * pmin
    movapd  %xmm2, %xmm5
    mulsd   %xmm0, %xmm5                    # 0.5*pmin in xmm5
    ucomisd %xmm5, %xmm14
    jb      .cond1_false

    # Condition 2: -0.1 * cmin >= div
    movapd  %xmm3, %xmm6
    mulsd   %xmm15, %xmm6                   # -0.1*cmin in xmm6
    ucomisd %xmm4, %xmm6
    jb      .cond2_false

    # Both conditions true
    mov     $1, %rax
    jmp     .store_shock

.cond1_false:
    xor     %rax, %rax
    jmp     .store_shock

.cond2_false:
    xor     %rax, %rax
    jmp     .store_shock

.store_shock:
    mov     %rax, (%r11)
    add     $8, %r11

    # Decrement loop counter and exit if done
    dec     %rcx
    jz      .end_loop

    # Shift window registers for next iteration
    movapd  %xmm8, %xmm5      # p_im1 = p_i
    movapd  %xmm9, %xmm6      # c_im1 = c_i
    movapd  %xmm10, %xmm7     # u_im1 = u_i
    movapd  %xmm11, %xmm8     # p_i = p_ip1
    movapd  %xmm12, %xmm9     # c_i = c_ip1
    movapd  %xmm13, %xmm10    # u_i = u_ip1

    # Load next cell (i+2) into xmm11, xmm12, xmm13
    movsd   (%r10), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   32(%r10), %xmm3
    movsd   40(%r10), %xmm4
    mulsd   %xmm3, %xmm4
    divsd   %xmm2, %xmm4
    sqrtsd  %xmm4, %xmm4
    movsd   %xmm3, %xmm11
    movsd   %xmm4, %xmm12
    movsd   8(%r10), %xmm13

    add     $56, %r10         # advance to next cell
    jmp     .loop

.end_loop:
    ret

.size spark_shockdetect, .-spark_shockdetect
