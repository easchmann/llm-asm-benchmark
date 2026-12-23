# jacobi2d.S - x86-64 implementation of 5-point Jacobi stencil
# void jacobi2d(long tsteps, long n, double *A, double *B)
# SysV calling convention: rdi=tsteps, rsi=n, rdx=A, rcx=B

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# Constants
#define ZERO 0x0
#define ONE  0x1
#define TWO  0x2

# Vector constant 0.2 (double)
    .section .rodata
    .align 16
point_two:
    .double 0.2, 0.2

    .text

jacobi2d:
    pushq %rbp
    movq %rsp, %rbp
    
    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load arguments
    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B
    
    # Load 0.2 constant into xmm15
    movapd point_two(%rip), %xmm15
    
    # Compute n-2 (interior size)
    movq %r13, %rcx
    subq $2, %rcx            # interior_size = n-2
    
    # Compute row stride in bytes: n * 8
    leaq (%r13,%r13,8), %rax # rax = 9*n (wrong, let's compute properly)
    shlq $3, %rax            # rax = 72*n (wrong)
    # Actually: stride = n * 8
    movq %r13, %rax
    shlq $3, %rax            # stride = n*8
    
    movq %rax, -8(%rbp)      # store stride
    
    # Loop over tsteps
    movq $0, %r11            # tstep counter (will increment)
tstep_loop:
    cmpq %r12, %r11
    jge done_tsteps
    
    # First pass: compute B from A
    # for i = 1 to n-2 (interior rows)
    movq $1, %r8             # i = 1
row_loop_B:
    cmpq %rcx, %r8
    jg end_rows_B            # i > n-2 -> done
    
    # i is in r8, compute row offsets
    movq %r8, %rax
    imulq %r13, %rax         # i*n
    shlq $3, %rax            # *8 for bytes => byte offset for row i
    addq %r14, %rax          # &A[i][0]
    movq %r8, %rbx
    addq $1, %rbx            # i+1
    imulq %r13, %rbx
    shlq $3, %rbx
    addq %r14, %rbx          # &A[i+1][0]
    movq %r8, %rdx
    subq $1, %rdx            # i-1
    imulq %r13, %rdx
    shlq $3, %rdx
    addq %r14, %rdx          # &A[i-1][0]
    
    # B row offset
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r15, %rax          # &B[i][0]
    
    # j = 1
    movq $1, %r9
col_loop_B:
    cmpq %rcx, %r9
    jg end_cols_B
    
    # Compute B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    # Load A[i][j-1]
    movq %r9, %r10
    decq %r10
    movsd (%r14,%r10,8), %xmm0   # Actually wrong: need to add to rax which already points to A[i][0]
    
    # Instead, let's compute directly from known addresses
    # We have rax=&A[i][0], rbx=&A[i+1][0], rdx=&A[i-1][0]
    # Need byte offset for column j: j*8
    movq %r9, %r10
    shlq $3, %r10              # j*8
    
    # Load A[i][j-1]
    movq %r10, %rsi
    subq $8, %rsi
    movsd (%rax,%rsi), %xmm0   # A[i][j-1]
    
    # Load A[i][j]
    movsd (%rax,%r10), %xmm1   # A[i][j]
    addsd %xmm1, %xmm0
    
    # Load A[i][j+1]
    movq %r10, %rsi
    addq $8, %rsi
    movsd (%rax,%rsi), %xmm1   # A[i][j+1]
    addsd %xmm1, %xmm0
    
    # Load A[i+1][j]
    movsd (%rbx,%r10), %xmm1   # A[i+1][j]
    addsd %xmm1, %xmm0
    
    # Load A[i-1][j]
    movsd (%rdx,%r10), %xmm1   # A[i-1][j]
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2 (stored in xmm15 low quad)
    mulsd %xmm15, %xmm0
    
    # Store to B[i][j]
    # B row start is still in rax? No, we overwrote. Need to recompute B section.
    # Actually rax still points to A row. We need separate.
    # Let's simplify: recompute B pointer each iteration for safety.
    
    # Recompute B[i][0] address
    movq %r8, %rsi
    imulq %r13, %rsi
    shlq $3, %rsi
    addq %r15, %rsi           # &B[i][0]
    movsd %xmm0, (%rsi,%r10)  # B[i][j]
    
    incq %r9
    jmp col_loop_B
end_cols_B:
    
    incq %r8
    jmp row_loop_B
end_rows_B:
    
    # Second pass: compute A from B
    # for i = 1 to n-2
    movq $1, %r8
row_loop_A:
    cmpq %rcx, %r8
    jg end_rows_A
    
    # Compute B row pointers
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r15, %rax           # &B[i][0]
    movq %r8, %rbx
    addq $1, %rbx
    imulq %r13, %rbx
    shlq $3, %rbx
    addq %r15, %rbx           # &B[i+1][0]
    movq %r8, %rdx
    subq $1, %rdx
    imulq %r13, %rdx
    shlq $3, %rdx
    addq %r15, %rdx           # &B[i-1][0]
    
    # A row pointer
    movq %r8, %rsi
    imulq %r13, %rsi
    shlq $3, %rsi
    addq %r14, %rsi           # &A[i][0]
    
    movq $1, %r9
col_loop_A:
    cmpq %rcx, %r9
    jg end_cols_A
    
    movq %r9, %r10
    shlq $3, %r10             # j*8
    
    # Load B[i][j-1]
    movq %r10, %rdi
    subq $8, %rdi
    movsd (%rax,%rdi), %xmm0   # B[i][j-1]
    
    # Load B[i][j]
    movsd (%rax,%r10), %xmm1
    addsd %xmm1, %xmm0
    
    # Load B[i][j+1]
    movq %r10, %rdi
    addq $8, %rdi
    movsd (%rax,%rdi), %xmm1
    addsd %xmm1, %xmm0
    
    # Load B[i+1][j]
    movsd (%rbx,%r10), %xmm1
    addsd %xmm1, %xmm0
    
    # Load B[i-1][j]
    movsd (%rdx,%r10), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store to A[i][j]
    movsd %xmm0, (%rsi,%r10)
    
    incq %r9
    jmp col_loop_A
end_cols_A:
    
    incq %r8
    jmp row_loop_A
end_rows_A:
    
    incq %r11
    jmp tstep_loop
done_tsteps:
    
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    movq %rbp, %rsp
    popq %rbp
    ret

    .size jacobi2d, .-jacobi2d
