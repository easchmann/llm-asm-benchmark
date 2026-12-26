/* x86-64 assembly implementation of heat3d function
 * void heat3d(long tsteps, long n, double *A, double *B)
 * 
 * Arguments (System V AMD64 ABI):
 * rdi = tsteps
 * rsi = n
 * rdx = A (pointer to array)
 * rcx = B (pointer to array)
 */

.globl heat3d
.type heat3d, @function

heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12      /* r12 = tsteps */
    mov %rsi, %r13     /* r13 = n */
    mov %rdx, %r14     /* r14 = A */
    mov %rcx, %r15     /* r15 = B */
    
    /* Check if tsteps <= 0 */
    cmp $0, %r12
    jle .done
    
    /* Check if n <= 2 (no interior elements) */
    cmp $3, %r13
    jl .done
    
    /* Main loop: for (long t = 0; t < tsteps; t++) */
    xor %r8, %r8        /* r8 = t counter */
    
.tstep_loop:
    cmp %r8, %r12
    jle .done
    
    /* First inner loop: A -> B */
    /* for (long i = 1; i < n - 1; i++) */
    mov $1, %r9         /* r9 = i */
    
.loop_i_ab:
    mov %r13, %rax
    dec %rax             /* rax = n - 1 */
    cmp %rax, %r9
    jge .loop_j_ba
    
    /* for (long j = 1; j < n - 1; j++) */
    mov $1, %r10        /* r10 = j */
    
.loop_j_ab:
    cmp %rax, %r10
    jge .next_i_ab
    
    /* for (long k = 1; k < n - 1; k++) */
    mov $1, %r11        /* r11 = k */
    
.loop_k_ab:
    cmp %rax, %r11
    jge .next_j_ab
    
    /* Compute index for A[i,j,k] = ((i*n + j)*n + k) */
    mov %r9, %rbx
    imul %r13, %rbx     /* rbx = i*n */
    add %r10, %rbx      /* rbx = i*n + j */
    imul %r13, %rbx     /* rbx = (i*n + j)*n */
    add %r11, %rbx      /* rbx = (i*n + j)*n + k */
    
    /* Load A[i,j,k] */
    movsd (%r14,%rbx,8), %xmm0     /* xmm0 = A[i,j,k] */
    
    /* Compute i+1, i-1 offsets */
    mov %r13, %rcx
    imul $8, %rcx       /* rcx = n*8 bytes */
    
    /* Load A[i+1,j,k] and A[i-1,j,k] */
    movsd (%r14,%rbx,8), %xmm1     /* xmm1 = A[i,j,k] (reload) */
    movsd (%r14,%rbx,8), %xmm2     /* xmm2 temporary */
    
    mov %rbx, %rax
    add %r13, %rax      /* rax = (i+1)*n + j)*n + k */
    movsd (%r14,%rax,8), %xmm3     /* xmm3 = A[i+1,j,k] */
    
    mov %rbx, %rax
    sub %r13, %rax      /* rax = ((i-1)*n + j)*n + k */
    movsd (%r14,%rax,8), %xmm4     /* xmm4 = A[i-1,j,k] */
    
    /* Load A[i,j+1,k] and A[i,j-1,k] */
    mov %rbx, %rax
    add %r13, %rax      /* rax for j+1: ((i*n + j+1)*n + k) = (i*n+j)*n + k + n */
    movsd (%r14,%rax,8), %xmm5     /* xmm5 = A[i,j+1,k] */
    
    mov %rbx, %rax
    sub %r13, %rax      /* rax for j-1 */
    movsd (%r14,%rax,8), %xmm6     /* xmm6 = A[i,j-1,k] */
    
    /* Load A[i,j,k+1] and A[i,j,k-1] */
    mov %rbx, %rax
    inc %rax            /* rax = (i*n+j)*n + k + 1 */
    movsd (%r14,%rax,8), %xmm7     /* xmm7 = A[i,j,k+1] */
    
    mov %rbx, %rax
    dec %rax            /* rax = (i*n+j)*n + k - 1 */
    movsd (%r14,%rax,8), %xmm8     /* xmm8 = A[i,j,k-1] */
    
    /* Compute: 0.125 * (A[i+1,j,k] - 2.0*A[i,j,k] + A[i-1,j,k]) */
    movsd %xmm3, %xmm9
    subsd %xmm1, %xmm9             /* xmm9 = A[i+1,j,k] - A[i,j,k] */
    subsd %xmm1, %xmm9             /* xmm9 = A[i+1,j,k] - 2*A[i,j,k] */
    addsd %xmm4, %xmm9             /* xmm9 += A[i-1,j,k] */
    mulsd .LC_EIGHTH, %xmm9        /* xmm9 *= 0.125 */
    
    /* Compute: 0.125 * (A[i,j+1,k] - 2.0*A[i,j,k] + A[i,j-1,k]) */
    movsd %xmm5, %xmm10
    subsd %xmm1, %xmm10            /* xmm10 = A[i,j+1,k] - A[i,j,k] */
    subsd %xmm1, %xmm10            /* xmm10 = A[i,j+1,k] - 2*A[i,j,k] */
    addsd %xmm6, %xmm10            /* xmm10 += A[i,j-1,k] */
    mulsd .LC_EIGHTH, %xmm10       /* xmm10 *= 0.125 */
    
    /* Compute: 0.125 * (A[i,j,k+1] - 2.0*A[i,j,k] + A[i,j,k-1]) */
    movsd %xmm7, %xmm11
    subsd %xmm1, %xmm11            /* xmm11 = A[i,j,k+1] - A[i,j,k] */
    subsd %xmm1, %xmm11            /* xmm11 = A[i,j,k+1] - 2*A[i,j,k] */
    addsd %xmm8, %xmm11            /* xmm11 += A[i,j,k-1] */
    mulsd .LC_EIGHTH, %xmm11       /* xmm11 *= 0.125 */
    
    /* Sum all three and add A[i,j,k] */
    addsd %xmm10, %xmm9            /* xmm9 += xmm10 */
    addsd %xmm11, %xmm9            /* xmm9 += xmm11 */
    addsd %xmm0, %xmm9             /* xmm9 += A[i,j,k] */
    
    /* Store B[i,j,k] */
    movsd %xmm9, (%r15,%rbx,8)
    
    inc %r11
    jmp .loop_k_ab
    
.next_j_ab:
    inc %r10
    jmp .loop_j_ab
    
.next_i_ab:
    inc %r9
    jmp .loop_i_ab
    
    /* Second inner loop: B -> A */
.loop_j_ba:
    mov $1, %r9         /* r9 = i */
    
.loop_i_ba:
    mov %r13, %rax
    dec %rax             /* rax = n - 1 */
    cmp %rax, %r9
    jge .next_tstep
    
    mov $1, %r10        /* r10 = j */
    
.loop_j_ba_inner:
    cmp %rax, %r10
    jge .next_i_ba
    
    mov $1, %r11        /* r11 = k */
    
.loop_k_ba:
    cmp %rax, %r11
    jge .next_j_ba_inner
    
    /* Compute index for B[i,j,k] */
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    
    /* Load B[i,j,k] */
    movsd (%r15,%rbx,8), %xmm0     /* xmm0 = B[i,j,k] */
    
    /* Load B[i+1,j,k] and B[i-1,j,k] */
    mov %rbx, %rax
    add %r13, %rax
    movsd (%r15,%rax,8), %xmm3     /* xmm3 = B[i+1,j,k] */
    
    mov %rbx, %rax
    sub %r13, %rax
    movsd (%r15,%rax,8), %xmm4     /* xmm4 = B[i-1,j,k] */
    
    /* Load B[i,j+1,k] and B[i,j-1,k] */
    mov %rbx, %rax
    add %r13, %rax
    movsd (%r15,%rax,8), %xmm5     /* xmm5 = B[i,j+1,k] */
    
    mov %rbx, %rax
    sub %r13, %rax
    movsd (%r15,%rax,8), %xmm6     /* xmm6 = B[i,j-1,k] */
    
    /* Load B[i,j,k+1] and B[i,j,k-1] */
    mov %rbx, %rax
    inc %rax
    movsd (%r15,%rax,8), %xmm7     /* xmm7 = B[i,j,k+1] */
    
    mov %rbx, %rax
    dec %rax
    movsd (%r15,%rax,8), %xmm8     /* xmm8 = B[i,j,k-1] */
    
    /* Same calculation as before but with B */
    movsd %xmm3, %xmm9
    subsd %xmm0, %xmm9
    subsd %xmm0, %xmm9
    addsd %xmm4, %xmm9
    mulsd .LC_EIGHTH, %xmm9
    
    movsd %xmm5, %xmm10
    subsd %xmm0, %xmm10
    subsd %xmm0, %xmm10
    addsd %xmm6, %xmm10
    mulsd .LC_EIGHTH, %xmm10
    
    movsd %xmm7, %xmm11
    subsd %xmm0, %xmm11
    subsd %xmm0, %xmm11
    addsd %xmm8, %xmm11
    mulsd .LC_EIGHTH, %xmm11
    
    addsd %xmm10, %xmm9
    addsd %xmm11, %xmm9
    addsd %xmm0, %xmm9
    
    /* Store A[i,j,k] */
    movsd %xmm9, (%r14,%rbx,8)
    
    inc %r11
    jmp .loop_k_ba
    
.next_j_ba_inner:
    inc %r10
    jmp .loop_j_ba_inner
    
.next_i_ba:
    inc %r9
    jmp .loop_i_ba
    
.next_tstep:
    inc %r8
    jmp .tstep_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC_EIGHTH:
    .double 0.125
