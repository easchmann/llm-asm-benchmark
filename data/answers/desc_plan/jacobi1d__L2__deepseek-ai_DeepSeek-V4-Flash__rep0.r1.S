.globl jacobi1d
.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14

    # Move arguments to callee-saved registers
    movq %rdi, %rbx          # rbx = tsteps
    movq %rsi, %rbp          # rbp = n
    movq %rdx, %r12          # r12 = A
    movq %rcx, %r13          # r13 = B

    # Compute interior count = n - 2
    subq $2, %rbp            # rbp = n - 2 (interior points count)

    # Load 1/3 constant
    movabs $0x3FD5555555555555, %rax  # double 1/3
    vmovq %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = {1/3, 1/3, 1/3, 1/3}

    # Process tsteps iterations
    xorq %r14, %r14          # step counter = 0

.Louter_loop:
    cmpq %r14, %rbx          # compare step counter with tsteps
    je .Ldone

    # Pass 1: Update B from A
    # Process vector chunks of 4 elements
    movq %r12, %rdx          # rdx = A base pointer (i=1)
    movq %r13, %rcx          # rcx = B base pointer
    movq %rbp, %r8           # r8 = remaining interior count
    shrq $2, %r8             # r8 = number of 4-element chunks
    testq %r8, %r8
    jz .Lpass1_tail

    # Align A to 32-byte boundary if possible, but handle unaligned
    movq %r8, %r9            # save chunk count
.Lpass1_vec_loop:
    # Load A[i-1], A[i], A[i+1], A[i+2] for i = 1,5,9,...
    vmovupd -8(%rdx), %ymm1    # ymm1 = A[i-1..i+2]
    vmovupd (%rdx), %ymm2      # ymm2 = A[i..i+3]
    vmovupd 8(%rdx), %ymm3     # ymm3 = A[i+1..i+4]
    
    vaddpd %ymm1, %ymm2, %ymm4 # ymm4 = A[i-1]+A[i] for 4 elements
    vaddpd %ymm3, %ymm4, %ymm4 # ymm4 = sum of 3 consecutive
    vmulpd %ymm0, %ymm4, %ymm4 # divide by 3
    
    vmovupd %ymm4, (%rcx)      # store to B[i..i+3]
    
    addq $32, %rdx             # advance A by 4 doubles
    addq $32, %rcx             # advance B by 4 doubles
    decq %r9
    jnz .Lpass1_vec_loop

.Lpass1_tail:
    # Handle remaining elements (0-3)
    movq %rbp, %r8
    andq $3, %r8               # r8 = remainder (0-3)
    testq %r8, %r8
    jz .Lpass2_start

    # Point rdx to A[i] where i = interior_count - remainder + 1
    movq %rbp, %rax
    andq $-4, %rax            # clear low 2 bits = vector count * 4
    leaq (%r12,%rax,8), %rdx  # rdx = A + (vec_count*4)*8
    leaq (%r13,%rax,8), %rcx  # rcx = B + (vec_count*4)*8

.Lpass1_tail_loop:
    vmovsd -8(%rdx), %xmm1
    vmovsd (%rdx), %xmm2
    vmovsd 8(%rdx), %xmm3
    vaddsd %xmm1, %xmm2, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx)
    
    addq $8, %rdx
    addq $8, %rcx
    decq %r8
    jnz .Lpass1_tail_loop

.Lpass2_start:
    # Pass 2: Update A from B
    movq %r13, %rdx          # rdx = B base pointer
    movq %r12, %rcx          # rcx = A base pointer
    movq %rbp, %r8           # r8 = remaining interior count
    shrq $2, %r8             # r8 = number of 4-element chunks
    movq %r8, %r9            # save chunk count
    testq %r9, %r9
    jz .Lpass2_tail

.Lpass2_vec_loop:
    vmovupd -8(%rdx), %ymm1    # ymm1 = B[i-1..i+2]
    vmovupd (%rdx), %ymm2      # ymm2 = B[i..i+3]
    vmovupd 8(%rdx), %ymm3     # ymm3 = B[i+1..i+4]
    
    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4
    
    vmovupd %ymm4, (%rcx)      # store to A[i..i+3]
    
    addq $32, %rdx
    addq $32, %rcx
    decq %r9
    jnz .Lpass2_vec_loop

.Lpass2_tail:
    movq %rbp, %r8
    andq $3, %r8               # r8 = remainder (0-3)
    testq %r8, %r8
    jz .Lstep_done

    movq %rbp, %rax
    andq $-4, %rax
    leaq (%r13,%rax,8), %rdx  # rdx = B + (vec_count*4)*8
    leaq (%r12,%rax,8), %rcx  # rcx = A + (vec_count*4)*8

.Lpass2_tail_loop:
    vmovsd -8(%rdx), %xmm1
    vmovsd (%rdx), %xmm2
    vmovsd 8(%rdx), %xmm3
    vaddsd %xmm1, %xmm2, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx)
    
    addq $8, %rdx
    addq $8, %rcx
    decq %r8
    jnz .Lpass2_tail_loop

.Lstep_done:
    incq %r14                 # increment step counter
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
