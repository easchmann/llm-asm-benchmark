    .globl bicg
    .type bicg, @function
bicg:
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
    
    # Save callee-saved
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    pushq %r10
    # 7 pushes = 56 bytes. r is now at [rsp+56+8+8] = [rsp+72]? 
    # Original [rsp+8] = r. After 7 pushes, new rsp = old rsp - 56.
    # Old rsp+8 = new rsp + 56 + 8 = new rsp + 64.
    # So r is at [rsp+64].
    
    movq 64(%rsp), %r10    # r pointer
    
    movq %rdi, %r12     # m
    movq %rsi, %r13     # n
    movq %rdx, %r14     # A
    movq %rcx, %r15     # s
    movq %r8, %rbx      # q
    movq %r9, %rbp      # p
    
    # Zero out s[0..m-1]
    xorpd %xmm0, %xmm0
    movq %r12, %rcx
    movq %r15, %rdi
.Lzero_s:
    testq %rcx, %rcx
    jle .Lzero_done
    # Process up to 8 at a time if rcx >= 1
    cmpq $1, %rcx
    jg .Lzero_vec
.Lzero_scalar:
    movsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    testq %rcx, %rcx
    jg .Lzero_scalar
    jmp .Lzero_done
.Lzero_vec:
    # We can just do scalar in a loop, it's simpler
    movsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jmp .Lzero_s
.Lzero_done:
    
    # Main loop: for i = 0 to n-1
    xorq %rcx, %rcx    # i = 0
.Louter:
    cmpq %r13, %rcx
    jge .Lend_outer
    
    # rdi = &A[i][0]
    leaq (%r14, %rcx, 8), %rax
    imulq %r12, %rax, %rax   # rax = i * m * 8... wait, need to multiply by 8 for bytes
    # Actually A is array of doubles, so &A[i][0] = A + i*m*8
    # Let me redo:
    leaq (%r14, %rcx, 8), %rax
    movq %r12, %rdx
    imulq %rdx, %rax, %rax
    # rax = (A + i*8) * m... that's wrong.
    # I need A + i * m * 8
    # leaq (%r14, %rcx, 8) gives A + 8*i
    # Then multiply by m? No.
    # &A[i][0] = A + i * m * sizeof(double) = A + i * m * 8
    # Let's compute: rax = i * m, then rax *= 8, then rax += A
    
    movq %rcx, %rax
    imulq %r12, %rax, %rax    # rax = i * m
    shlq $3, %rax             # rax = i * m * 8
    addq %r14, %rax           # rax = A + i*m*8 = &A[i][0]
    
    # Load r[i]
    leaq (%r10, %rcx, 8), %rdx
    movsd (%rdx), %xmm0       # xmm0 = r[i]
    
    # Inner loop: for j = 0 to m-1
    xorq %rdx, %rdx           # j = 0
    xorpd %xmm1, %xmm1        # accumulator for q[i]
    movq %r12, %rsi           # counter = m
    
.Linner:
    testq %rsi, %rsi
    jle .Linner_done
    
    # A[i][j] is at rax + 8*j
    leaq (%rax, %rdx, 8), %rdi
    movsd (%rdi), %xmm2       # A[i][j]
    
    # q[i] += A[i][j] * p[j]
    leaq (%rbp, %rdx, 8), %rdi
    movsd (%rdi), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    # s[j] += A[i][j] * r[i]
    leaq (%r15, %rdx, 8), %rdi
    movsd (%rdi), %xmm3
    movsd %xmm2, %xmm4        # save A[i][j]
    movsd %xmm0, %xmm2        # xmm2 = r[i]
    mulsd %xmm2, %xmm4        # xmm4 = A[i][j] * r[i]
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rdi)
    
    addq $8, %rdx
    decq %rsi
    jmp .Linner
    
.Linner_done:
    # Store q[i]
    leaq (%rbx, %rcx, 8), %rdi
    movsd %xmm1, (%rdi)
    
    incq %rcx
    jmp .Louter
    
.Lend_outer:
    popq %r10
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size bicg, .-bicg
