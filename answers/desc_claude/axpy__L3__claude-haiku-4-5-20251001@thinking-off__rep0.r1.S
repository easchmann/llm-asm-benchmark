/* axpy: y = y + a*x
 * Arguments (System V x86-64):
 *   rdi = n (long)
 *   xmm0 = a (double)
 *   rsi = x (const double *)
 *   rdx = y (double *)
 */

.globl axpy
.type axpy, @function

axpy:
    /* Check if n <= 0 */
    test %rdi, %rdi
    jle .L_exit
    
    /* Broadcast scalar a to both slots of xmm0 */
    shufpd $0, %xmm0, %xmm0
    
    xor %rcx, %rcx  /* element counter */
    
.L_loop:
    cmp %rdi, %rcx
    jge .L_exit
    
    /* Load single element (use movsd for safety) */
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    
    movsd %xmm2, (%rdx, %rcx, 8)
    
    inc %rcx
    jmp .L_loop

.L_exit:
    ret
