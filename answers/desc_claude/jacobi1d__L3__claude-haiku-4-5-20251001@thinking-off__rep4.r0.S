/* x86-64 assembly implementation of jacobi1d
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 * 
 * Arguments (System V AMD64 ABI):
 * rdi = tsteps
 * rsi = n
 * rdx = A
 * rcx = B
 */

.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Handle edge case where n < 3 or tsteps < 1 */
    cmp $1, %rdi            /* if tsteps < 1 */
    jl .exit
    cmp $3, %rsi            /* if n < 3 */
    jl .exit
    
    mov %rdi, %r12          /* r12 = tsteps */
    mov %rsi, %r13          /* r13 = n */
    mov %rdx, %r14          /* r14 = A */
    mov %rcx, %r15          /* r15 = B */
    
.timestep_loop:
    /* Process B: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i in [1, n-2] */
    mov $1, %rbx            /* rbx = i = 1 */
    
.b_loop:
    cmp %r13, %rbx          /* if i >= n */
    jge .b_loop_end
    
    /* Load A[i-1], A[i], A[i+1] */
    mov %rbx, %rax
    dec %rax
    movsd (%r14, %rax, 8), %xmm0   /* A[i-1] */
    
    movsd (%r14, %rbx, 8), %xmm1   /* A[i] */
    
    mov %rbx, %rax
    inc %rax
    cmp %r13, %rax          /* if i+1 >= n, stop */
    jge .b_loop_end
    movsd (%r14, %rax, 8), %xmm2   /* A[i+1] */
    
    /* Compute average: (A[i-1] + A[i] + A[i+1]) / 3 */
    addsd %xmm1, %xmm0      /* xmm0 = A[i-1] + A[i] */
    addsd %xmm2, %xmm0      /* xmm0 = A[i-1] + A[i] + A[i+1] */
    
    movsd .three(%rip), %xmm3
    divsd %xmm3, %xmm0      /* xmm0 = sum / 3 */
    
    /* Store to B[i] */
    movsd %xmm0, (%r15, %rbx, 8)
    
    inc %rbx
    jmp .b_loop
    
.b_loop_end:
    
    /* Process A: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in [1, n-2] */
    mov $1, %rbx            /* rbx = i = 1 */
    
.a_loop:
    cmp %r13, %rbx          /* if i >= n */
    jge .a_loop_end
    
    /* Load B[i-1], B[i], B[i+1] */
    mov %rbx, %rax
    dec %rax
    movsd (%r15, %rax, 8), %xmm0   /* B[i-1] */
    
    movsd (%r15, %rbx, 8), %xmm1   /* B[i] */
    
    mov %rbx, %rax
    inc %rax
    cmp %r13, %rax          /* if i+1 >= n, stop */
    jge .a_loop_end
    movsd (%r15, %rax, 8), %xmm2   /* B[i+1] */
    
    /* Compute average: (B[i-1] + B[i] + B[i+1]) / 3 */
    addsd %xmm1, %xmm0      /* xmm0 = B[i-1] + B[i] */
    addsd %xmm2, %xmm0      /* xmm0 = B[i-1] + B[i] + B[i+1] */
    
    movsd .three(%rip), %xmm3
    divsd %xmm3, %xmm0      /* xmm0 = sum / 3 */
    
    /* Store to A[i] */
    movsd %xmm0, (%r14, %rbx, 8)
    
    inc %rbx
    jmp .a_loop
    
.a_loop_end:
    
    dec %r12                /* tsteps-- */
    jnz .timestep_loop
    
.exit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.three:
    .double 3.0
