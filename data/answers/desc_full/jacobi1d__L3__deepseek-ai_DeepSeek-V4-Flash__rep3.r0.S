    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    # We'll process interior elements, indices 1..n-2
    # Number of interior elements: n-2
    movq %r13, %rax
    subq $2, %rax            # rax = n-2 (interior count)
    movq %rax, %r11          # keep interior count

    # Check if interior count > 0 (n >= 3 guaranteed)
    testq %rax, %rax
    jle .Ldone               # if <=0, nothing to do

    # Main loop over tsteps
.Ltloop:
    # --- First stage: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i=1..n-2 ---
    # Load A[0] and A[1] initially
    movq %r14, %rax          # pointer to A
    movq %r15, %rbx          # pointer to B
    movq %r11, %rcx          # interior count

    # Load first A values
    movsd (%rax), %xmm0      # A[0]
    addq $8, %rax
    movsd (%rax), %xmm1      # A[1]
    addq $8, %rax

    # One iteration per interior element
.LBloop:
    # Load A[i+1] (next element)
    movsd (%rax), %xmm2      # A[i+1]
    
    # Compute (A[i-1] + A[i] + A[i+1])
    addsd %xmm1, %xmm0       # xmm0 = A[i-1] + A[i]
    addsd %xmm2, %xmm0       # xmm0 = A[i-1] + A[i] + A[i+1]
    
    # Divide by 3
    movsd .Lthree(%rip), %xmm3
    divsd %xmm3, %xmm0
    
    # Store to B[i]
    movsd %xmm0, (%rbx)
    
    # Shift for next iteration
    movdqa %xmm1, %xmm0      # A[i] becomes new A[i-1]
    movdqa %xmm2, %xmm1      # A[i+1] becomes new A[i]
    addq $8, %rax
    addq $8, %rbx
    
    decq %rcx
    jnz .LBloop

    # --- Second stage: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i=1..n-2 ---
    # Now using B as source, A as destination
    movq %r15, %rax          # pointer to B
    movq %r14, %rbx          # pointer to A
    movq %r11, %rcx          # interior count

    # Load first B values
    movsd (%rax), %xmm0      # B[0]
    addq $8, %rax
    movsd (%rax), %xmm1      # B[1]
    addq $8, %rax

.LAloop:
    movsd (%rax), %xmm2      # B[i+1]
    
    # (B[i-1] + B[i] + B[i+1])
    addsd %xmm1, %xmm0       # xmm0 = B[i-1] + B[i]
    addsd %xmm2, %xmm0       # xmm0 = B[i-1] + B[i] + B[i+1]
    
    divsd .Lthree(%rip), %xmm0  # divide by 3
    
    movsd %xmm0, (%rbx)      # store to A[i]
    
    # Shift
    movdqa %xmm1, %xmm0
    movdqa %xmm2, %xmm1
    addq $8, %rax
    addq $8, %rbx
    
    decq %rcx
    jnz .LAloop

    # Decrement tsteps
    decq %r12
    jnz .Ltloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .size jacobi1d, .-jacobi1d
