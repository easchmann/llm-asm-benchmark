.text
.globl spark_cfldt

/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 * rdi = n
 * rsi = q
 * xmm0 = dx
 * xmm1 = cfl
 */

spark_cfldt:
    push %rbp
    mov %rsp, %rbp
    
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    
    /* Initialize max_rate to 0 */
    xorpd %xmm2, %xmm2      /* max_rate = 0.0 */
    
    /* Check if n <= 0 */
    test %rdi, %rdi
    jle .return_dbg_max
    
    /* Loop over cells */
    xor %rcx, %rcx          /* cell index i = 0 */
    
.cell_loop:
    cmp %rcx, %rdi
    jge .loop_end
    
    /* Calculate offset: 56*i (7 doubles * 8 bytes) */
    mov %rcx, %rax
    imul $56, %rax
    
    /* Load density (q[7*i+0]) */
    movsd (%rsi, %rax), %xmm3
    
    /* Load x-velocity (q[7*i+1]) */
    movsd 8(%rsi, %rax), %xmm4
    
    /* Load pressure (q[7*i+4]) */
    movsd 32(%rsi, %rax), %xmm5
    
    /* Load gamma (q[7*i+5]) */
    movsd 40(%rsi, %rax), %xmm6
    
    /* Calculate |u_x| */
    movsd %xmm4, %xmm7
    andpd .abs_mask(%rip), %xmm7
    
    /* Calculate sound speed: sqrt(gamma * pressure / density) */
    movsd %xmm6, %xmm8
    mulsd %xmm5, %xmm8
    divsd %xmm3, %xmm8
    sqrtsd %xmm8, %xmm8
    
    /* rate = (|u_x| + sound_speed) / dx */
    addsd %xmm8, %xmm7
    divsd %xmm0, %xmm7
    
    /* max_rate = max(max_rate, rate) */
    comisd %xmm2, %xmm7
    jbe .skip_update
    movsd %xmm7, %xmm2
    
.skip_update:
    inc %rcx
    jmp .cell_loop
    
.loop_end:
    /* Check if max_rate is zero */
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    je .return_dbg_max
    
    /* Return cfl / max_rate */
    movsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    jmp .done
    
.return_dbg_max:
    /* Return DBL_MAX */
    movsd .dbg_max(%rip), %xmm0
    
.done:
    pop %rbp
    ret

.section .rodata
.abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
.dbg_max:
    .quad 0x7FEFFFFFFFFFFFFF
