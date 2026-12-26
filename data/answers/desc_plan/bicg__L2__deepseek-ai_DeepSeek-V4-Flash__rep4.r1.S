    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save m and n
    movq %rdi, %rbx          # rbx = m
    movq %rsi, %rbp          # rbp = n

    # Load r pointer from stack (7th argument at rsp+48 after 6 pushes)
    movq 48(%rsp), %r15      # r15 = r

    # Save pointers we need to keep (rcx=s, r8=q, r9=p, rdx=A are already in place)

    # Initialize s to zero
    vxorps %ymm0, %ymm0, %ymm0  # zero vector

    movq %rcx, %rax          # rax = s pointer
    movq %rbx, %r14          # r14 = m
    shrq $2, %r14            # r14 = m / 4 (full vector count)
    
    # Full-vector zeroing
    movq %r14, %r12
    testq %r12, %r12
    je  .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%rax)
    addq $32, %rax
    decq %r12
    jnz .Lzero_vec

.Lzero_tail:
    # Handle remaining 0-3 elements
    movq %rbx, %r12
    andq $3, %r12
    testq %r12, %r12
    je  .Lzero_done
.Lzero_scalar:
    movsd %xmm0, (%rax)
    addq $8, %rax
    decq %r12
    jnz .Lzero_scalar
.Lzero_done:

    # Outer loop over i = 0..n-1
    xorl %r12d, %r12d        # r12 = i = 0
.Louter_loop:
    cmpq %rbp, %r12
    jge .Ldone

    # Compute row_ptr = A + i*m
    movq %r12, %rax          # rax = i
    imulq %rbx, %rax         # rax = i*m
    shlq $3, %rax            # rax = i*m*8 (byte offset)
    leaq (%rdx,%rax), %r14   # r14 = row_ptr = A + i*m

    # Load r[i] scalar - keep it in xmm3 for the entire inner loop
    movsd (%r15,%r12,8), %xmm3   # xmm3 = r[i]

    # q[i] accumulator vector = 0
    vxorps %ymm0, %ymm0, %ymm0

    # Inner loop over j
    xorl %r13d, %r13d        # r13 = j = 0
    
    # Check if we should do vector loop (m >= 4)
    movq %rbx, %rax
    cmp $4, %rax
    jl  .Linner_tail

.Linner_vec:
    # If j > m-4, go to tail
    leaq -4(%rbx), %rax      # rax = m-4
    cmpq %rax, %r13
    jg  .Linner_tail

    # Load A[j..j+3]
    vmovupd (%r14,%r13,8), %ymm1   # ymm1 = A[row_ptr + j*8]

    # Load p[j..j+3]
    vmovupd (%r9,%r13,8), %ymm2    # ymm2 = p[j..j+3]

    # q accum += A * p (use ymm6 as temporary)
    vmulpd %ymm1, %ymm2, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0

    # broadcast r[i] to all lanes
    vbroadcastsd %xmm3, %ymm4      # ymm4 = r[i] replicated

    # load s[j..j+3]
    vmovupd (%rcx,%r13,8), %ymm5   # ymm5 = s[j..j+3]

    # s[j..j+3] += A * r[i]
    vmulpd %ymm1, %ymm4, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5

    # store back to s
    vmovupd %ymm5, (%rcx,%r13,8)

    addq $4, %r13
    jmp .Linner_vec

.Linner_tail:
    # Handle remaining elements (0-3)
    cmpq %rbx, %r13
    jge .Linner_done

    # Save r[i] in xmm7 for tail loop
    movapd %xmm3, %xmm7

.Ltail_loop:
    movsd (%r14,%r13,8), %xmm1     # xmm1 = A[row_ptr + j*8]
    movsd (%r9,%r13,8), %xmm2      # xmm2 = p[j]
    mulsd %xmm1, %xmm2             # xmm2 = A*p[j]
    vaddsd %xmm2, %xmm0, %xmm0     # q accum scalar part (accumulate in xmm0)

    # For s accumulation, use xmm7 (preserved r[i])
    movsd (%rcx,%r13,8), %xmm5     # xmm5 = s[j]
    mulsd %xmm7, %xmm1             # xmm1 = A*r[i]
    addsd %xmm1, %xmm5             # xmm5 = s[j] + A*r[i]
    movsd %xmm5, (%rcx,%r13,8)     # store s[j]

    incq %r13
    cmpq %rbx, %r13
    jl  .Ltail_loop

.Linner_done:
    # Horizontally sum ymm0 to get q[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = low128 + high128
    vpermilpd $1, %xmm0, %xmm1     # xmm1 = high lane of xmm0
    vaddsd %xmm1, %xmm0, %xmm0     # xmm0 = q[i]

    # store q[i]
    movsd %xmm0, (%r8,%r12,8)

    incq %r12
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size bicg, .-bicg
