    .text
    .globl jacobi2d
    .type jacobi2d, @function

/* 
   void jacobi2d(long tsteps, long n, double *A, double *B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B
   
   For each step:
   - Compute B from A
   - Compute A from B
*/

jacobi2d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # align stack

    movq %rdi, %r12         # tsteps
    movq %rsi, %r13         # n
    movq %rdx, %r14         # A
    movq %rcx, %r15         # B

    # Check for small n (need at least 3 interior points in each row)
    cmpq $5, %r13
    jl .small_n

    # Compute various row sizes
    leaq -2(%r13), %rax     # n-2 = number of interior columns
    movq %rax, %rbp         # keep interior columns count

    # Precompute offsets for row jumps
    leaq (%r13,%r13,8), %rax  # 9*n (for double = 8 bytes)
    leaq (%rax,%rax,4), %rax  # 45*n
    addq %rax, %rax           # 90*n - unused, let's keep it simple
    # Better: 
    # row_size_bytes = n * 8
    leaq (%r13,%r13,8), %rax   # n*8 (since 8*n)
    movq %rax, %r11            # row step bytes

    # Loop over tsteps
1:  # outer loop over tsteps
    # Process B = f(A)
    # Process A = f(B)
    
    # For each interior row i = 1 to n-2
    movq $1, %rbx            # row index i for A->B
    movq $1, %rbp            # row index i for B->A
    
    # Compute A interior rows
    # We'll process row pairs to improve performance
    # First B = f(A) for all interior rows
    leaq (%r14,%r11), %rax   # A + n*8 (row 1)
    leaq (%r15,%r11), %rcx   # B + n*8 (row 1)
    movq $1, %rbp            # row index
    jmp .b_loop_start

.b_loop:
    # Process row i of B from A
    # B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    movq %rbp, %r8           # i
    imulq %r13, %r8          # i*n
    leaq (%r14,%r8,8), %r9   # &A[i][0]
    leaq (%r15,%r8,8), %r10  # &B[i][0]
    
    # Row i-1
    subq %r13, %r8           # (i-1)*n
    leaq (%r14,%r8,8), %rsi  # &A[i-1][0]
    # Row i+1 (for next iteration)
    addq %r13, %r8           # i*n
    addq %r13, %r8           # (i+1)*n
    leaq (%r14,%r8,8), %rdi  # &A[i+1][0]
    
    # Process interior columns j = 1 to n-2
    movq $1, %rsi2           # use rsi as column index
    # Use vectorization: we can process two doubles per SSE2 double-precision
    # But to simplify, let's do scalar for now, then vectorize later
    
    movl %r13d, %r8d         # n
    subl $2, %r8d            # n-2
    movq $1, %rcx            # j
    
.b_col_loop:
    # Load A[i][j]
    movsd (%r9,%rcx,8), %xmm0
    # A[i][j-1]
    addsd -8(%r9,%rcx,8), %xmm0
    # A[i][j+1]
    addsd 8(%r9,%rcx,8), %xmm0
    # A[i-1][j]
    addsd (%rsi,%rcx,8), %xmm0
    # A[i+1][j]
    addsd (%rdi,%rcx,8), %xmm0
    # Multiply by 0.2
    mulsd .Lvec5(%rip), %xmm0
    # Store to B
    movsd %xmm0, (%r10,%rcx,8)
    
    incq %rcx
    cmpq %r8d, %rcx          # compare j with n-2
    jle .b_col_loop
    
    # Next row
    incq %rbp
    addq %r11, %r9
    addq %r11, %r10
    addq %r11, %rsi
    addq %r11, %rdi
    leaq -2(%r13), %r8d
    cmpq %r8d, %rbp
    jle .b_loop
    
    # Now compute A = f(B) using similar logic
    leaq (%r15,%r11), %rax   # B + n*8 (row 1)
    leaq (%r14,%r11), %rcx   # A + n*8 (row 1)
    movq $1, %rbp            # row index
    
.a_loop:
    # Process row i of A from B
    movq %rbp, %r8
    imulq %r13, %r8
    leaq (%r15,%r8,8), %r9   # &B[i][0]
    leaq (%r14,%r8,8), %r10  # &A[i][0]
    
    # Row B[i-1]
    subq %r13, %r8
    leaq (%r15,%r8,8), %rsi
    # Row B[i+1]
    addq %r13, %r8
    addq %r13, %r8
    leaq (%r15,%r8,8), %rdi
    
    movq $1, %rcx            # j
    
.a_col_loop:
    movsd (%r9,%rcx,8), %xmm0
    addsd -8(%r9,%rcx,8), %xmm0
    addsd 8(%r9,%rcx,8), %xmm0
    addsd (%rsi,%rcx,8), %xmm0
    addsd (%rdi,%rcx,8), %xmm0
    mulsd .Lvec5(%rip), %xmm0
    movsd %xmm0, (%r10,%rcx,8)
    
    incq %rcx
    movq %r13, %r8
    subq $2, %r8
    cmpq %r8, %rcx
    jle .a_col_loop
    
    incq %rbp
    addq %r11, %r9
    addq %r11, %r10
    addq %r11, %rsi
    addq %r11, %rdi
    movq %r13, %r8
    subq $2, %r8
    cmpq %r8, %rbp
    jle .a_loop
    
    # Decrement tsteps and loop
    decq %r12
    jnz 1b
    
    jmp .done
    
.small_n:
    # Handle small n case with scalar code (n <= 4)
    # Interiors are i,j where 1<=i,j<=n-2, so only i=1,j=1 if n=3
    # Actually for n=3, interior is just (1,1)
    movq $1, %rbp
    
.small_loop:
    # B[1][1] = 0.2*(A[1][1]+A[1][0]+A[1][2]+A[2][1]+A[0][1])
    movsd 8(%r14,%r13,8), %xmm0    # A[1][1]
    addsd (%r14,%r13,8), %xmm0      # A[1][0]
    addsd 16(%r14,%r13,8), %xmm0    # A[1][2]
    addsd 8(%r14,%r13,8,2), %xmm0   # A[2][1] (since 2*n*8 + 8)
    addsd 8(%r14), %xmm0            # A[0][1]
    mulsd .Lvec5(%rip), %xmm0
    movsd %xmm0, 8(%r15,%r13,8)     # B[1][1]
    
    # A[1][1] = 0.2*(B[1][1]+B[1][0]+B[1][2]+B[2][1]+B[0][1])
    movsd 8(%r15,%r13,8), %xmm0
    addsd (%r15,%r13,8), %xmm0
    addsd 16(%r15,%r13,8), %xmm0
    addsd 8(%r15,%r13,8,2), %xmm0
    addsd 8(%r15), %xmm0
    mulsd .Lvec5(%rip), %xmm0
    movsd %xmm0, 8(%r14,%r13,8)
    
    decq %r12
    jnz .small_loop
    jmp .done

.done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 8
.Lvec5:
    .double 0.2
    .size jacobi2d, .-jacobi2d
