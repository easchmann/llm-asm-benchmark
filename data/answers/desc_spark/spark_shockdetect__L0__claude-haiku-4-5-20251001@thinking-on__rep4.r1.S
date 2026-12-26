.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # rdi = n, rsi = q, xmm0 = tiny, rdx = shock
    
    cmp $0, %rdi
    jle .L_done
    
    xor %r8, %r8                    # i = 0
    
.L_loop:
    cmp %r8, %rdi
    jle .L_done
    
    # Calculate base offset: rax = 56 * i (byte offset to cell i-1)
    mov %r8, %rax
    imul $56, %rax
    
    # Get minp from cells i-1, i, i+1
    movsd 32(%rsi,%rax), %xmm1      # Q(i-1, PRES)
    movsd 88(%rsi,%rax), %xmm2      # Q(i, PRES)
    movsd 144(%rsi,%rax), %xmm3     # Q(i+1, PRES)
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1              # xmm1 = minp
    
    # Speed of sound for cell i-1
    movsd (%rsi,%rax), %xmm4        # rho for i-1
    maxsd %xmm0, %xmm4              # max(rho, tiny)
    movsd 40(%rsi,%rax), %xmm5      # gamma for i-1
    movsd 32(%rsi,%rax), %xmm6      # p for i-1
    mulsd %xmm6, %xmm5              # gamma * p
    divsd %xmm4, %xmm5              # / max(rho, tiny)
    sqrtsd %xmm5, %xmm4             # sqrt
    
    # Speed of sound for cell i
    movsd 56(%rsi,%rax), %xmm5      # rho for i
    maxsd %xmm0, %xmm5
    movsd 96(%rsi,%rax), %xmm6      # gamma for i
    movsd 88(%rsi,%rax), %xmm7      # p for i
    mulsd %xmm7, %xmm6              # gamma * p
    divsd %xmm5, %xmm6
    sqrtsd %xmm6, %xmm5
    minsd %xmm5, %xmm4
    
    # Speed of sound for cell i+1
    movsd 112(%rsi,%rax), %xmm5     # rho for i+1
    maxsd %xmm0, %xmm5
    movsd 152(%rsi,%rax), %xmm6     # gamma for i+1
    movsd 144(%rsi,%rax), %xmm7     # p for i+1
    mulsd %xmm7, %xmm6              # gamma * p
    divsd %xmm5, %xmm6
    sqrtsd %xmm6, %xmm5
    minsd %xmm5, %xmm4              # xmm4 = minc
    
    # divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    movsd 120(%rsi,%rax), %xmm5     # Q(i+1, VELX)
    subsd 8(%rsi,%rax), %xmm5       # - Q(i-1, VELX)
    mulsd .L_half(%rip), %xmm5      # * 0.5
    
    # gradp = |0.5 * (Q(i+1, PRES) - Q(i-1, PRES))|
    movsd 144(%rsi,%rax), %xmm6     # Q(i+1, PRES)
    subsd 32(%rsi,%rax), %xmm6      # - Q(i-1, PRES)
    mulsd .L_half(%rip), %xmm6      # * 0.5
    andpd .L_abs_mask(%rip), %xmm6  # abs
    
    # Check condition 1: |gradp| >= 0.5 * minp
    movsd %xmm1, %xmm2
    mulsd .L_half(%rip), %xmm2      # 0.5 * minp
    comisd %xmm2, %xmm6             # compare |gradp| with 0.5*minp
    jb .L_no_shock                   # if |gradp| < 0.5*minp, no shock
    
    # Check condition 2: -(0.1 * minc) >= divv
    movsd %xmm4, %xmm2
    mulsd .L_point_one(%rip), %xmm2 # 0.1 * minc
    xorpd .L_sign_bit(%rip), %xmm2  # negate
    comisd %xmm5, %xmm2             # compare -0.1*minc with divv
    jb .L_no_shock                   # if -0.1*minc < divv, no shock
    
    # Both conditions met
    mov $1, %r9
    jmp .L_store
    
.L_no_shock:
    xor %r9, %r9
    
.L_store:
    mov %r9, (%rdx,%r8,8)
    inc %r8
    jmp .L_loop
    
.L_done:
    ret

.section .rodata
.align 8
.L_half:        .double 0.5
.L_point_one:   .double 0.1
.L_abs_mask:    .quad 0x7FFFFFFFFFFFFFFF
.L_sign_bit:    .quad 0x8000000000000000
