    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = 2*tsteps (half-steps), rsi = n, rdx = A, rcx = B
    leaq (%rdi,%rdi), %rdi
    
    # Load constant 0.125
    vbroadcastsd .Lcst(%rip), %ymm15

    # r15 = 8*n*n (plane stride)
    movq %rsi, %r15
    imulq %rsi, %r15
    shlq $3, %r15
    
    # r13 = 8*n (row stride)
    movq %rsi, %r13
    shlq $3, %r13
    
    # r11 = 1 + ((n-2) & -4) - vector end
    movq %rsi, %rax
    subq $2, %rax
    andq $-4, %rax
    addq $1, %rax
    movq %rax, %r11

.Lhalf_loop:
    # r8 = i
    movq $1, %r8
    
.Li_loop:
    cmpq %rsi, %r8
    jge .Ldone_half
    
    # r9 = (i*n)*8
    movq %r8, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r9
    
    # r10 = j
    movq $1, %r10
    
.Lj_loop:
    cmpq %rsi, %r10
    jge .Lnext_i
    
    # Compute offset = ((i*n)+j)*n*8
    leaq (%r9,%r10,8), %rax   # (i*n + j)*8
    imulq %rsi, %rax
    shlq $3, %rax
    
    # r12 = source line pointer, r14 = dest line pointer
    leaq (%rdx,%rax), %r12
    leaq (%rcx,%rax), %r14
    
    # Set up six pointers for this (i,j)
    movq %r12, %rbx
    subq %r15, %rbx             # i-1 plane
    movq %r12, %rbp
    addq %r15, %rbp             # i+1 plane
    movq %r12, %rax
    subq %r13, %rax             # j-1 row
    movq %r12, %rcx
    addq %r13, %rcx             # j+1 row
    
    # Save j-1 and j+1 pointers in rdi and rsi temporarily
    # (they're not needed until we've set up pointers, and we'll put them back)
    # Actually, rdi is the half-step counter, rsi is n - need to be careful
    # Use stack to save them
    pushq %rax                   # j-1 pointer
    pushq %rcx                   # j+1 pointer
    
    # k loop - scalar first for simplicity, then vector
    # Actually let's do vector first with proper register usage
    movq $1, %r10               # k = 1
    
    # Load six pointers into registers for k loop
    # Reuse: rbx=i-1, rbp=i+1, stack[0]=j-1, stack[1]=j+1, 
    # r12=center, k-1/k+1 computed from r12 and r10
    popq %r8                     # j+1 pointer
    popq %r9                     # j-1 pointer
    # Now r8=j+1, r9=j-1, rbx=i-1, rbp=i+1, r12=center
    
    # k vector loop
    cmpq %r11, %r10
    jge .Lscalar_start
    
.Lvec_loop:
    # c = r12 + k*8
    movq %r10, %rax
    shlq $3, %rax
    
    vmovupd (%r12,%rax), %ymm0      # center
    vmovupd (%rbx,%rax), %ymm1      # i-1
    vmovupd (%rbp,%rax), %ymm2      # i+1
    vmovupd (%r9,%rax), %ymm3       # j-1
    vmovupd (%r8,%rax), %ymm4       # j+1
    
    # k-1 and k+1
    leaq -8(%r12,%rax), %rcx
    leaq 8(%r12,%rax), %rdi
    vmovupd (%rcx), %ymm5           # k-1
    vmovupd (%rdi), %ymm6           # k+1
    
    # Compute d_i = (i+1) - 2*c + (i-1)
    vsubpd %ymm2, %ymm0, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7
    vaddpd %ymm1, %ymm7, %ymm7
    
    # d_j = (j+1) - 2*c + (j-1)
    vsubpd %ymm4, %ymm0, %ymm8
    vsubpd %ymm0, %ymm8, %ymm8
    vaddpd %ymm3, %ymm8, %ymm8
    
    # d_k = (k+1) - 2*c + (k-1)
    vsubpd %ymm6, %ymm0, %ymm9
    vsubpd %ymm0, %ymm9, %ymm9
    vaddpd %ymm5, %ymm9, %ymm9
    
    # result = ((0.125*d_i + 0.125*d_j) + 0.125*d_k) + c
    vmulpd %ymm15, %ymm7, %ymm7
    vmulpd %ymm15, %ymm8, %ymm8
    vmulpd %ymm15, %ymm9, %ymm9
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm9, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7
    
    # Store to destination
    vmovupd %ymm7, (%r14,%rax)
    
    addq $4, %r10
    cmpq %r11, %r10
    jl .Lvec_loop
    
.Lscalar_start:
    # k scalar loop
    cmpq %rsi, %r10
    jge .Lnext_j_scalar
    
.Lscalar_loop:
    movq %r10, %rax
    shlq $3, %rax
    
    # Load scalar values
    movsd (%r12,%rax), %xmm0
    movsd (%rbx,%rax), %xmm1
    movsd (%rbp,%rax), %xmm2
    movsd (%r9,%rax), %xmm3
    movsd (%r8,%rax), %xmm4
    movsd -8(%r12,%rax), %xmm5
    movsd 8(%r12,%rax), %xmm6
    
    # d_i
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm2, %xmm8
    subsd %xmm7, %xmm8
    addsd %xmm1, %xmm8
    mulsd %xmm15, %xmm8
    
    # d_j
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm4, %xmm9
    subsd %xmm7, %xmm9
    addsd %xmm3, %xmm9
    mulsd %xmm15, %xmm9
    
    # d_k
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm6, %xmm10
    subsd %xmm7, %xmm10
    addsd %xmm5, %xmm10
    mulsd %xmm15, %xmm10
    
    # result
    addsd %xmm8, %xmm9
    addsd %xmm10, %xmm9
    addsd %xmm0, %xmm9
    movsd %xmm9, (%r14,%rax)
    
    incq %r10
    cmpq %rsi, %r10
    jl .Lscalar_loop
    
.Lnext_j_scalar:
    # Restore rdi (half-step counter) and rsi (n) - they weren't changed
    # Actually we pushed rsi and rdi earlier, but we popped them as j-1/j+1
    # Wait, we popped j+1 into r8 and j-1 into r9 - that was correct
    # rdi and rsi are preserved
    incq %r10
    movq %r10, %rax
    cmpq %rsi, %r10
    jl .Lj_loop
    # Fall through to next i
    jmp .Lnext_i

.Lnext_i:
    incq %r8
    jmp .Li_loop

.Ldone_half:
    # Swap source/destination
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Lhalf_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 32
.Lcst:
    .double 0.125
    .fill 3,8,0
