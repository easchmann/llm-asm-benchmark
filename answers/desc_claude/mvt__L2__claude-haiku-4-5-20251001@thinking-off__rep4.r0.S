.text
.globl mvt

/* void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
   rdi = n
   rsi = x1
   rdx = x2
   rcx = y_1
   r8 = y_2
   r9 = A
*/

mvt:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */
    
    /* Check if n < 1 */
    cmp $1, %rdi
    jl .Lend
    
    /* x1 = x1 + A * y_1 */
    xor %r10, %r10           /* i = 0 */
.Lloop_x1:
    cmp %rdi, %r10
    jge .Lloop_x2_start
    
    /* Load x1[i] */
    movsd (%rsi, %r10, 8), %xmm0
    
    /* Compute sum = A[i][0]*y_1[0] + ... + A[i][n-1]*y_1[n-1] */
    xorpd %xmm1, %xmm1      /* sum = 0 */
    xor %r11, %r11          /* j = 0 */
    
.Linner_x1:
    cmp %rdi, %r11
    jge .Linner_x1_end
    
    /* A[i*n + j] is at r9 + (i*n + j)*8 */
    mov %r10, %r12
    imul %rdi, %r12
    add %r11, %r12
    movsd (%r9, %r12, 8), %xmm2
    
    /* y_1[j] */
    movsd (%rcx, %r11, 8), %xmm3
    
    /* sum += A[i][j] * y_1[j] */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r11
    jmp .Linner_x1
    
.Linner_x1_end:
    /* x1[i] += sum */
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi, %r10, 8)
    
    inc %r10
    jmp .Lloop_x1
    
.Lloop_x2_start:
    /* x2 = x2 + A^T * y_2 */
    /* A^T[i][j] = A[j][i], so x2[i] += sum of A[j][i] * y_2[j] for all j */
    xor %r10, %r10           /* i = 0 */
.Lloop_x2:
    cmp %rdi, %r10
    jge .Lend
    
    /* Load x2[i] */
    movsd (%rdx, %r10, 8), %xmm0
    
    /* Compute sum = A[0][i]*y_2[0] + ... + A[n-1][i]*y_2[n-1] */
    xorpd %xmm1, %xmm1      /* sum = 0 */
    xor %r11, %r11          /* j = 0 */
    
.Linner_x2:
    cmp %rdi, %r11
    jge .Linner_x2_end
    
    /* A[j][i] is at r9 + (j*n + i)*8 */
    mov %r11, %r12
    imul %rdi, %r12
    add %r10, %r12
    movsd (%r9, %r12, 8), %xmm2
    
    /* y_2[j] */
    movsd (%r8, %r11, 8), %xmm3
    
    /* sum += A[j][i] * y_2[j] */
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r11
    jmp .Linner_x2
    
.Linner_x2_end:
    /* x2[i] += sum */
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx, %r10, 8)
    
    inc %r10
    jmp .Lloop_x2
    
.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
