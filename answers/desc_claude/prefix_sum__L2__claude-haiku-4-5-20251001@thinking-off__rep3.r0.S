.globl prefix_sum
.text

/*
 * void prefix_sum(long n, const long *a, long *out)
 * rdi = n
 * rsi = a (input array)
 * rdx = out (output array)
 *
 * Compute inclusive prefix sum: out[i] = sum(a[0..i])
 */

prefix_sum:
    /* Handle n=1 case first */
    cmp $1, %rdi
    jne .L_general
    
    /* n=1: out[0] = a[0] */
    mov (%rsi), %rax
    mov %rax, (%rdx)
    ret

.L_general:
    /* For general case, use scalar loop since prefix sum has
     * inherent sequential dependency that makes vectorization difficult.
     * out[i] depends on out[i-1], so we must process sequentially.
     */
    
    /* rdi = n
     * rsi = a
     * rdx = out
     * rcx will be loop counter (i)
     * rax will hold running sum
     */
    
    xor %rcx, %rcx          /* rcx = 0 (i = 0) */
    xor %rax, %rax          /* rax = 0 (sum = 0) */
    
.L_loop:
    cmp %rcx, %rdi          /* compare i with n */
    jle .L_done
    
    /* Load a[i] and add to running sum */
    mov (%rsi, %rcx, 8), %r8 /* r8 = a[i] */
    add %r8, %rax            /* rax += a[i] */
    
    /* Store result to out[i] */
    mov %rax, (%rdx, %rcx, 8) /* out[i] = rax */
    
    inc %rcx                 /* i++ */
    jmp .L_loop
    
.L_done:
    ret
