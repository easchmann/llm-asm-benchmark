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
    
    /* Precompute n*8 for quick offset calculation */
    mov %r13, %r8
    shl $3, %r8         /* r8 = n*8 (byte stride for next i) */
    
    /* Main loop: for (long t = 0; t < tsteps; t++) */
    xor %r9, %r9        /* r9 = t counter */
    
.tstep_loop:
    cmp %r9, %r12
    jle .done
    
    /* First inner loop: A -> B */
    /* for (long i = 1; i < n - 1; i++) */
    mov $1, %r10        /* r10 = i */
    
.loop_i_1:
    mov %r13, %rax
    dec %rax             /* rax = n - 1 */
    cmp %rax, %r10
    jge .loop_i_2_start
    
    /* for (long j = 1; j < n - 1; j++) */
    mov $1, %r11        /* r11 = j */
    
.loop_j_1:
    cmp %rax, %r11
    jge .next_i_1
    
    /* for (long k = 1; k < n - 1; k++) */
    mov $1, %rbx        /* rbx = k */
    
.loop_k_1:
    cmp %rax, %rbx
    jge .next_j_1
    
    /* Compute index for A[i,j,k] = ((i*n + j)*n + k) */
    mov %r10, %rcx
    imul %r13, %rcx     /* rcx = i*n */
    add %r11, %rcx      /* rcx = i*n + j */
    imul %r13, %rcx     /* rcx = (i*n + j)*n */
    add %rbx, %rcx      /* rcx = (i*n + j)*n + k (element index) */
    
    /* Load center value A[i,j,k] */
    movsd (%r14,%rcx,8), %xmm0
    
    /* Load A[i+1,j,k] = A[i,j,k + n*n] */
    mov %rcx, %rdx
    add %r13, %rdx
    imul %r13, %rdx
    /* Actually: ((i+1)*n + j)*n + k = (i*n+j)*n + k + n*n */
    mov %rcx, %rdx
    add %r8, %rdx       /* rdx = element index + n*8 bytes... no wait */
    
    /* Let me recalculate more carefully */
    /* ((i+1)*n + j)*n + k = ((i*n + j)*n + k) + n*n in element units */
    mov %r13, %rdx
    imul %r13, %rdx     /* rdx = n*n */
    mov %rcx, %rsi
    add %rdx, %rsi      /* rsi = index of A[i+1,j,k] */
    movsd (%r14,%rsi,8), %xmm1
    
    /* Load A[i-1,j,k] */
    mov %rcx, %rsi
    sub %rdx, %rsi      /* rsi = index of A[i-1,j,k] */
    movsd (%r14,%rsi,8), %xmm2
    
    /* Load A[i,j+1,k] = A[i,j,k] + n in element units */
    mov %rcx, %rsi
    add %r13, %rsi
    movsd (%r14,%rsi,8), %xmm3
    
    /* Load A[i,j-1,k] = A[i,j,k] - n */
    mov %rcx, %rsi
    sub %r13, %rsi
    movsd (%r14,%rsi,8), %xmm4
    
    /* Load A[i,j,k+1] */
    mov %rcx, %rsi
    add $1, %rsi
    movsd (%r14,%rsi,8), %xmm5
    
    /* Load A[i,j,k-1] */
    mov %rcx, %rsi
    sub $1, %rsi
    movsd (%r14,%rsi,8), %xmm6
    
    /* Compute Laplacian contributions */
    /* Term 1: 0.125 * (A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]) */
    movsd %xmm1, %xmm7
    subsd %xmm0, %xmm7
    subsd %xmm0, %xmm7
    addsd %xmm2, %xmm7
    mulsd .LC_EIGHTH, %xmm7
    
    /* Term 2: 0.125 * (A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]) */
    movsd %xmm3, %xmm8
    subsd %xmm0, %xmm8
    subsd %xmm0, %xmm8
    addsd %xmm4, %xmm8
    mulsd .LC_EIGHTH, %xmm8
    
    /* Term 3: 0.125 * (A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]) */
    movsd %xmm5, %xmm9
    subsd %xmm0, %xmm9
    subsd %xmm0, %xmm9
    addsd %xmm6, %xmm9
    mulsd .LC_EIGHTH, %xmm9
    
    /* Sum: term1 + term2 + term3 + A[i,j,k] */
    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7
    addsd %xmm0, %xmm7
    
    /* Store B[i,j,k] */
    movsd %xmm7, (%r15,%rcx,8)
    
    inc %rbx
    jmp .loop_k_1
    
.next_j_1:
    inc %r11
    jmp .loop_j_1
    
.next_i_1:
    inc %r10
    jmp .loop_i_1
    
    /* Second inner loop: B -> A */
.loop_i_2_start:
    mov $1, %r10        /* r10 = i */
    
.loop_i_2:
    mov %r13, %rax
    dec %rax             /* rax = n - 1 */
    cmp %rax, %r10
    jge .next_tstep
    
    mov $1, %r11        /* r11 = j */
    
.loop_j_2:
    cmp %rax, %r11
    jge .next_i_2
    
    mov $1, %rbx        /* rbx = k */
    
.loop_k_2:
    cmp %rax, %rbx
    jge .next_j_2
    
    /* Compute index for B[i,j,k] */
    mov %r10, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    imul %r13, %rcx
    add %rbx, %rcx
    
    /* Load center value B[i,j,k] */
    movsd (%r15,%rcx,8), %xmm0
    
    /* Load B[i+1,j,k] */
    mov %r13, %rdx
    imul %r13, %rdx     /* rdx = n*n */
    mov %rcx, %rsi
    add %rdx, %rsi
    movsd (%r15,%rsi,8), %xmm1
    
    /* Load B[i-1,j,k] */
    mov %rcx, %rsi
    sub %rdx, %rsi
    movsd (%r15,%rsi,8), %xmm2
    
    /* Load B[i,j+1,k] */
    mov %rcx, %rsi
    add %r13, %rsi
    movsd (%r15,%rsi,8), %xmm3
    
    /* Load B[i,j-1,k] */
    mov %rcx, %rsi
    sub %r13, %rsi
    movsd (%r15,%rsi,8), %xmm4
    
    /* Load B[i,j,k+1] */
    mov %rcx, %rsi
    add $1, %rsi
    movsd (%r15,%rsi,8), %xmm5
    
    /* Load B[i,j,k-1] */
    mov %rcx, %rsi
    sub $1, %rsi
    movsd (%r15,%rsi,8), %xmm6
    
    /* Term 1 */
    movsd %xmm1, %xmm7
    subsd %xmm0, %xmm7
    subsd %xmm0, %xmm7
    addsd %xmm2, %xmm7
    mulsd .LC_EIGHTH, %xmm7
    
    /* Term 2 */
    movsd %xmm3, %xmm8
    subsd %xmm0, %xmm8
    subsd %xmm0, %xmm8
    addsd %xmm4, %xmm8
    mulsd .LC_EIGHTH, %xmm8
    
    /* Term 3 */
    movsd %xmm5, %xmm9
    subsd %xmm0, %xmm9
    subsd %xmm0, %xmm9
    addsd %xmm6, %xmm9
    mulsd .LC_EIGHTH, %xmm9
    
    /* Sum */
    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7
    addsd %xmm0, %xmm7
    
    /* Store A[i,j,k] */
    movsd %xmm7, (%r14,%rcx,8)
    
    inc %rbx
    jmp .loop_k_2
    
.next_j_2:
    inc %r11
    jmp .loop_j_2
    
.next_i_2:
    inc %r10
    jmp .loop_i_2
    
.next_tstep:
    inc %r9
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
