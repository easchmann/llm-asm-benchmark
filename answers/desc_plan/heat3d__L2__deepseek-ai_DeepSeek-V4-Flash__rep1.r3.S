    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq %rsi, %r12           # r12 = n
    movq %rsi, %rbx
    imulq %rsi, %rbx          # rbx = n*n (plane size in elements)
    
    # byte offsets
    movq %rbx, %rax
    shlq $3, %rax             # i_stride = n*n*8
    movq %rax, %r15           # r15 = i-stride in bytes
    
    movq %r12, %rax
    shlq $3, %rax             # j_stride = n*8
    movq %rax, %r14           # r14 = j-stride in bytes
    
    # load constant 0.125 into xmm15 once
    movsd .Lc125(%rip), %xmm15
    
    # r13 = source pointer base (A), rdi = dest pointer base (B)
    movq %rdx, %r13           # r13 = A
    movq %rcx, %rdi           # rdi = B
    
    # r10 = tsteps loop counter
    movq %rdi, %r10           # save original rdi (B) before overwriting? 
    # Actually we need the original rdi (B) for phase 2 swap. Let's store in a different reg.
    # Use r8 for tsteps, and r9 for original B
    movq %rcx, %r9            # r9 = original B (dest for phase 1)
    # we already have rdi = B, r13 = A, but we need to keep them
	
    # step loop counter
    movq %rdi, %rax           # save B pointer? no - we'll use a register
    # Let's use r8 for tsteps and keep r13=A, rdi=B as in plan
    movq %rsi, %rax           # this is wrong - we need r8 = tsteps
    # Actually rsi holds n, so let's use r8 for tsteps
    movq %rdi, %r10           # save B pointer? B is already in rdi
    # Simpler: use rbx for plane size, r12 for n, r13=A, rdi=B
    # Use r8 for tsteps
    movq %rdi, %rax           # save B in rax? no - just use r8 for tsteps later
    
    # Let's redo: r8 = tsteps, r13=A, rdi=B, r12=n, rbx=n*n, r15=i_stride, r14=j_stride
    movq %rdi, %r8            # save tsteps? No, we need rdi for B.
    # We'll store tsteps in r8
    movq %rsi, %rax           # get n
    # r8 = tsteps
  
    # correct: save tsteps in r8
    movq %rdi, %r8            # overwriting rdi - we have B in rdi!
    # we shouldn't overwrite rdi. Let's use r8 as tsteps initially.
    
    # Actually let's start over cleanly:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Save tsteps in r8
    movq %rdi, %r8
    movq %rsi, %r12           # n
    imulq %rsi, %rbx          # rbx = n*n (removed: use rbx = n*n)
    # set rbx = n*n
    movq %rsi, %rbx
    imulq %rsi, %rbx
    movq %rbx, %rax
    shlq $3, %rax
    movq %rax, %r15           # i_stride
    movq %r12, %rax
    shlq $3, %rax
    movq %rax, %r14           # j_stride
    
    # pointers
    movq %rdx, %r13           # A
    movq %rcx, %rdi           # B (dest for phase 1)
    # keep B in rdi for phase 1, r13 = A
    # r8 = tsteps
    
    # load 0.125
    movsd .Lc125(%rip), %xmm15
    
step_loop:
    testq %r8, %r8
    jz done
    
    # Phase 1: B = A + 0.125*laplacian(A)
    # use rsi as i, rcx as j, r9 as k counter
    movq $1, %rsi             # i = 1
    movq %r12, %rax
    subq $2, %rax             # n-2
    movq %rax, %r11           # upper bound for i/j
    
L1_i_loop:
    cmpq %r11, %rsi
    jg L1_phase_done
    
    movq $1, %rcx             # j = 1
    
L1_j_loop:
    cmpq %r11, %rcx
    jg L1_next_i
    
    # compute offset for (i,j,1) 
    # offset = ((i*n + j)*n + 1) * 8
    movq %rsi, %rax
    imulq %r12, %rax          # i*n
    addq %rcx, %rax           # + j
    imulq %r12, %rax          # *n
    addq $1, %rax             # +1 for k=1
    shlq $3, %rax             # *8
    
    # source pointer = A + offset (A in r13)
    leaq (%r13,%rax), %rdx    # rdx = source ptr (A)
    # dest pointer = B + offset (B in rdi)
    leaq (%rdi,%rax), %r9     # r9 = dest ptr (B)
    
    # k loop from 1 to n-2
    movq $1, %rax             # k = 1
    movq %r12, %r10
    subq $2, %r10             # n-2
    
L1_k_loop:
    cmpq %r10, %rax
    jg L1_next_j
    
    # scalar: load center
    movsd (%rdx), %xmm0       # A[k]
    
    # left / right
    movsd -8(%rdx), %xmm1     # A[k-1]
    movsd 8(%rdx), %xmm2      # A[k+1]
    
    # i-1 / i+1
    movq %rdx, %rbx
    subq %r15, %rbx
    movsd (%rbx), %xmm3       # A[i-1]
    movq %rdx, %rbx
    addq %r15, %rbx
    movsd (%rbx), %xmm4       # A[i+1]
    
    # j-1 / j+1
    movq %rdx, %rbx
    subq %r14, %rbx
    movsd (%rbx), %xmm5       # A[j-1]
    movq %rdx, %rbx
    addq %r14, %rbx
    movsd (%rbx), %xmm6       # A[j+1]
    
    # compute laplacian
    addsd %xmm2, %xmm1        # left + right
    addsd %xmm4, %xmm3        # i-1 + i+1
    addsd %xmm6, %xmm5        # j-1 + j+1
    addsd %xmm1, %xmm3
    addsd %xmm5, %xmm3        # sum of 6 neighbors
    
    # 6*center
    movsd %xmm0, %xmm7
    mulsd %xmm0, %xmm7        # A[k]*A[k] (wrong)
    # actually we need 6*A[k]
    # do it differently:
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7        # 2*center
    addsd %xmm0, %xmm7        # 3*center
    addsd %xmm0, %xmm7        # 4*center
    addsd %xmm0, %xmm7        # 5*center
    addsd %xmm0, %xmm7        # 6*center
    
    subsd %xmm7, %xmm3        # laplacian
    
    # B[k] = A[k] + 0.125*laplacian
    movapd %xmm3, %xmm7
    mulsd %xmm15, %xmm7       # 0.125*laplacian
    addsd %xmm0, %xmm7
    movsd %xmm7, (%r9)
    
    # advance
    addq $8, %rdx
    addq $8, %r9
    incq %rax
    jmp L1_k_loop
    
L1_next_j:
    incq %rcx
    jmp L1_j_loop
    
L1_next_i:
    incq %rsi
    jmp L1_i_loop
    
L1_phase_done:
    
    # Phase 2: compute A = B + 0.125*laplacian(B)
    # swap: source = B (rdi), dest = A (r13)
    # Save current B pointer, set source to B, dest to A
    movq %r13, %r10           # save A
    movq %rdi, %r13           # source = B
    movq %r10, %rdi           # dest = A
    
    # i loop
    movq $1, %rsi
    movq %r12, %rax
    subq $2, %rax
    movq %rax, %r11
    
L2_i_loop:
    cmpq %r11, %rsi
    jg L2_phase_done
    
    movq $1, %rcx
L2_j_loop:
    cmpq %r11, %rcx
    jg L2_next_i
    
    movq %rsi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    imulq %r12, %rax
    addq $1, %rax
    shlq $3, %rax
    
    leaq (%r13,%rax), %rdx    # source = B + offset
    leaq (%rdi,%rax), %r9     # dest = A + offset
    
    movq $1, %rax
    movq %r12, %r10
    subq $2, %r10
    
L2_k_loop:
    cmpq %r10, %rax
    jg L2_next_j
    
    movsd (%rdx), %xmm0
    movsd -8(%rdx), %xmm1
    movsd 8(%rdx), %xmm2
    
    movq %rdx, %rbx
    subq %r15, %rbx
    movsd (%rbx), %xmm3
    movq %rdx, %rbx
    addq %r15, %rbx
    movsd (%rbx), %xmm4
    
    movq %rdx, %rbx
    subq %r14, %rbx
    movsd (%rbx), %xmm5
    movq %rdx, %rbx
    addq %r14, %rbx
    movsd (%rbx), %xmm6
    
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm1, %xmm3
    addsd %xmm5, %xmm3
    
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    
    subsd %xmm7, %xmm3
    
    movapd %xmm3, %xmm7
    mulsd %xmm15, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm7, (%r9)
    
    addq $8, %rdx
    addq $8, %r9
    incq %rax
    jmp L2_k_loop
    
L2_next_j:
    incq %rcx
    jmp L2_j_loop
    
L2_next_i:
    incq %rsi
    jmp L2_i_loop
    
L2_phase_done:
    
    # swap back: source = A, dest = B for next step
    movq %r13, %rax
    movq %rdi, %r13           # source = A
    movq %rax, %rdi           # dest = B
    
    decq %r8
    jmp step_loop
    
done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .section .rodata
.Lc125:
    .double 0.125
