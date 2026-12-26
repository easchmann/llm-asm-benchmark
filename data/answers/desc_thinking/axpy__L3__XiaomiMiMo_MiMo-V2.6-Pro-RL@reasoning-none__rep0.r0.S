    .text
    .globl axpy
    .type  axpy, @function
axpy:
    /* Arguments (System V AMD64 ABI):
       rdi = n (number of elements)
       xmm0 = a (scalar multiplier)
       rsi = x (pointer to input array)
       rdx = y (pointer to result array, input/output)
    */

    vhpd $1, %xmm0, %xmm0       /* duplicate 'a' into both halves of xmm0 */

    /* Check if n is a multiple of 4 */
    movq %rdi, %r9
    andq $3, %r9
    jnz .Ltail_scalar           /* if n % 4 != 0, handle tail first */
    jmp .Lmain_avx2             /* else jump straight to the main loop */

.Ltail_scalar:
    /* Process the remaining 1-3 elements using scalar SSE2 */
    /* Multiply 'a' (in xmm0) by 'a' to re-broadcast single value to low half
       Actually, clang broadcasts by vhpd $1 (doubles a both lanes). We can extract
       using just the low lane for scalar ops. */
    cvtsi2sdq %rdi, %xmm9       /* dummy to avoid nan issues if needed, unused */
    /* Argument n -> rdi, x -> rsi, y -> rdx */
    
    /* Load scalar 'a' (low half of xmm0 is 'a' originally, but we polluted it with vhpd $1? No, vhpd $1 broadcasts imm-to-high: 
       high(double) = imm = 1?? Wait vhpd $1 would move from XMM to past XMM. Actually vhpd takes source. 
       Use vmovddup %xmm0 -> it broadcasts low double of xmm0 to both lanes */
    
    vmovddup %xmm0, %xmm0       /* Broadcast low double of 'a' across xmm0 */

.Lloop_tail:
    movsd (%rsi), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lloop_tail
    ret

.Lmain_avx2:
    /* n is divisible by 4. Loop reads/writes 4 doubles at a time (32 bytes) using AVX. */
    
    /* vmovddup %xmm0, %xmm0 broadcasts low double of xmm0 to both halves. 
       To broadcast 'a' fully to 4 lanes in ymm0, we use vinsertf128 $1, %xmm0, %ymm0, %ymm0 
       or vmovddup %xmm0, %xmm0 followed by vinsertf128. 
       Simpler approach: vmovddup %xmm0, %xmm0, then vpermq $0, %ymm0, %ymm0 (broadcast qwords in ymm0). */
    vmovddup %xmm0, %xmm0
    vpermq $0, %ymm0, %ymm0     /* Broadcast qwords in ymm0 */

    /* Divide n by 4 to get the loop trip count */
    shrq $2, %rdi

.Lloop_ymm:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd %ymm2, (%rdx), %ymm3
    vmovupd %ymm3, (%rdx)
    addq $32, %rsi
    addq $32, %rdx
    decq %rdi
    jnz .Lloop_ymm
    ret

    .size axpy, .-axpy
