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
    # stride_i = n*n*8
    # stride_j = n*8
    # stride_k = 8
    
    movq %rbx, %rax
    shlq $3, %rax             # rsi_stride = n*n*8
    movq %rax, %r15           # r15 = i-stride in bytes
    
    movq %r12, %rax
    shlq $3, %rax             # j_stride = n*8
    movq %rax, %r14           # r14 = j-stride in bytes
    
    # r13 = current source, rdi = current dest
    # We'll use r13 for source pointer base, rdi for dest pointer base
    
    # step loop
    movq %rdi, %r10           # r10 = tsteps (save it)
    movq %rdx, %r13           # r13 = A
    movq %rcx, %rdi           # rdi = B
    
step_loop:
    testq %r10, %r10
    jz done
    
    # Phase 1: compute B = A + 0.125*(laplacian of A)
    # i loop: i from 1 to n-2
    movq $1, %rax             # i = 1
    movq %r12, %r11
    subq $2, %r11             # n-2
    
L1_i_loop:
    cmpq %r11, %rax
    jg L1_phase_done
    
    # j loop: j from 1 to n-2
    movq $1, %rbx             # j = 1
    movq %r12, %r9
    subq $2, %r9              # n-2
    
L1_j_loop:
    cmpq %r9, %rbx
    jg L1_next_i
    
    # compute inner pointer for k=1
    # offset = ((i*n + j)*n + 1) * 8
    movq %rax, %rcx
    imulq %r12, %rcx          # i*n
    addq %rbx, %rcx           # + j
    imulq %r12, %rcx          # *n
    addq $1, %rcx             # +1 for k=1
    shlq $3, %rcx             # *8
    
    # source pointer = A + offset
    leaq (%r13,%rcx), %rsi    # rsi = source ptr for k loop
    # dest pointer = B + offset
    leaq (%rdi,%rcx), %rdx    # rdx = dest ptr for k loop
    
    # k loop: k from 1 to n-2
    movq $1, %rcx             # k = 1
    movq %r12, %r8
    subq $2, %r8              # n-2
    
L1_k_loop:
    cmpq %r8, %rcx
    jg L1_next_j
    
    # scalar version for simplicity, one element at a time
    # center: A[k]
    movsd (%rsi), %xmm0
    
    # left neighbor: A[k-1]
    movsd -8(%rsi), %xmm1
    
    # right neighbor: A[k+1]
    movsd 8(%rsi), %xmm2
    
    # i-1 neighbor: A[k - n*n]
    movq %rsi, %rax
    subq %r15, %rax
    movsd (%rax), %xmm3
    
    # i+1 neighbor: A[k + n*n]
    movq %rsi, %rax
    addq %r15, %rax
    movsd (%rax), %xmm4
    
    # j-1 neighbor: A[k - n]
    movq %rsi, %rax
    subq %r14, %rax
    movsd (%rax), %xmm5
    
    # j+1 neighbor: A[k + n]
    movq %rsi, %rax
    addq %r14, %rax
    movsd (%rax), %xmm6
    
    # compute laplacian
    # laplacian = (right + left + down + up + front + back) - 6*center
    addsd %xmm2, %xmm1        # left + right
    addsd %xmm4, %xmm3        # down + up
    addsd %xmm6, %xmm5        # front + back
    addsd %xmm1, %xmm3
    addsd %xmm5, %xmm3        # sum of all neighbors
    movsd %xmm0, %xmm7
    mulsd $6, %xmm7           # 6*center
    subsd %xmm7, %xmm3        # laplacian
    
    # B[k] = A[k] + 0.125 * laplacian
    movsd .Lc125(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm7, (%rdx)
    
    # advance
    addq $8, %rsi
    addq $8, %rdx
    incq %rcx
    jmp L1_k_loop
    
L1_next_j:
    incq %rbx
    jmp L1_j_loop
    
L1_next_i:
    incq %rax
    jmp L1_i_loop
    
L1_phase_done:
    
    # Phase 2: compute A = B + 0.125*(laplacian of B)
    # swap source and dest
    movq %r13, %rax
    movq %rdi, %r13           # source = B
    movq %rax, %rdi           # dest = A
    
    # i loop: i from 1 to n-2
    movq $1, %rax             # i = 1
    movq %r12, %r11
    subq $2, %r11             # n-2
    
L2_i_loop:
    cmpq %r11, %rax
    jg L2_phase_done
    
    # j loop: j from 1 to n-2
    movq $1, %rbx             # j = 1
    movq %r12, %r9
    subq $2, %r9              # n-2
    
L2_j_loop:
    cmpq %r9, %rbx
    jg L2_next_i
    
    # compute inner pointer for k=1
    # offset = ((i*n + j)*n + 1) * 8
    movq %rax, %rcx
    imulq %r12, %rcx          # i*n
    addq %rbx, %rcx           # + j
    imulq %r12, %rcx          # *n
    addq $1, %rcx             # +1 for k=1
    shlq $3, %rcx             # *8
    
    # source pointer = B + offset (r13 is B now)
    leaq (%r13,%rcx), %rsi    # rsi = source ptr
    # dest pointer = A + offset (rdi is A now)
    leaq (%rdi,%rcx), %rdx    # rdx = dest ptr
    
    # k loop: k from 1 to n-2
    movq $1, %rcx             # k = 1
    movq %r12, %r8
    subq $2, %r8              # n-2
    
L2_k_loop:
    cmpq %r8, %rcx
    jg L2_next_j
    
    # scalar version
    movsd (%rsi), %xmm0
    
    movsd -8(%rsi), %xmm1
    movsd 8(%rsi), %xmm2
    
    movq %rsi, %rax
    subq %r15, %rax
    movsd (%rax), %xmm3
    
    movq %rsi, %rax
    addq %r15, %rax
    movsd (%rax), %xmm4
    
    movq %rsi, %rax
    subq %r14, %rax
    movsd (%rax), %xmm5
    
    movq %rsi, %rax
    addq %r14, %rax
    movsd (%rax), %xmm6
    
    # compute laplacian
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm1, %xmm3
    addsd %xmm5, %xmm3
    movsd %xmm0, %xmm7
    mulsd $6, %xmm7
    subsd %xmm7, %xmm3
    
    # A[k] = B[k] + 0.125 * laplacian
    movsd .Lc125(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm7, (%rdx)
    
    # advance
    addq $8, %rsi
    addq $8, %rdx
    incq %rcx
    jmp L2_k_loop
    
L2_next_j:
    incq %rbx
    jmp L2_j_loop
    
L2_next_i:
    incq %rax
    jmp L2_i_loop
    
L2_phase_done:
    
    # swap back for next step
    movq %r13, %rax
    movq %rdi, %r13           # source = A
    movq %rax, %rdi           # dest = B
    
    # decrement step counter
    decq %r10
    jmp step_loop
    
done:
    # restore callee-saved
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .section .rodata
.Lc125:
    .double 0.125
