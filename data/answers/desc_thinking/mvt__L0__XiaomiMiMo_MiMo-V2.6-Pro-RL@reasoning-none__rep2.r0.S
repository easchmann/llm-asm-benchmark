.globl mvt
.text

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)

mvt:
    # Arguments:
    #   rdi: n
    #   rsi: *x1
    #   rdx: *x2
    #   rcx: *y_1
    #   r8: *y_2
    #   r9: *A

    pushq %rbp
    movq %rsp, %rbp

    # --- Part 1: x1[i] = x1[i] + sum_j(A[i*n+j]*y_1[j]) ---
    
    # Outer loop variables for part 1
    pushq %rbx # save rbx, x1 'i' counter
    pushq %r12 # save r12, n
    pushq %r13 # save r13, x1 pointer
    pushq %r14 # save r14, A pointer
    pushq %r15 # save r15, rcx (y_1 pointer) because we need rcx for loop j
    movq %rdi, %r12 # r12 = n
    movq %rsi, %r13 # r13 = x1
    movq %r9,  %r14 # r14 = A

    # Calculate row stride in bytes: n * 8
    movq %r12, %r8  # r8 = n
    shlq $3, %r8    # r8 = n * 8 (row_stride_bytes)

    # Outer loop 1 (i)
    xorq %rbx, %rbx

.Louter1_start:
    cmpq %r12, %rbx
    jge .Louter1_end

    # Setup for inner loop 1 (j)
    xorpd %xmm1, %xmm1  # sum = 0.0
    movq $4, %rcx       # not used for loop count initially
    movq %r12, %rcx     # inner loop count = n
    movq %r15, %rax     # rax = y_1 pointer
    movq %r14, %rsi     # rsi = A row pointer

    # Inner loop 1 vectorization
    movq %rcx, %rdi
    shrq $2, %rdi       # count / 4 for vector loop
    jz .Linner1_scalar_start

.Linner1_vec:
    vmovupd (%rsi), %ymm0
    vmovupd (%rax), %ymm2
    vmulpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm0, %ymm1, %ymm1
    addq $32, %rsi
    addq $32, %rax
    decq %rdi
    jnz .Linner1_vec

    vextractf128 $1, %ymm1, %xmm3
    addpd %xmm3, %xmm1
    vextractf128 $0, %ymm1, %ymm1

.Linner1_scalar_start:
    movq %rcx, %rdi
    andq $3, %rdi       # remaining elements
    jz .Linner1_end

    xorpd %xmm0, %xmm0
    xorpd %xmm2, %xmm2

.Linner1_scalar:
    movsd (%rsi), %xmm0
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    addq $8, %rsi
    addq $8, %rax
    decq %rdi
    jnz .Linner1_scalar

.Linner1_end:
    # x1[i] += sum
    movsd (%r13, %rbx, 8), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r13, %rbx, 8)

    # Prepare for next x1 iteration
    addq %r8, %r14      # A += row_stride
    incq %rbx
    jmp .Louter1_start

.Louter1_end:

    # Part 2 setup
    # Restore rcx, rdx, rsi to original y_1, x2, x1? No, better use stack values or specific registers.
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # We need original values. We pushed r15(rcx), r13(rsi), r12(rdi), r14(r9).
    # rdx and r8 were not overwritten. 
    
    popq %r15 # restore rcx
    popq %r14 # restore r9
    popq %r13 # restore rsi
    popq %r12 # restore rdi
    popq %rbx

    vzeroupper

    # Save needed registers again for part 2
    pushq %rbx # i
    pushq %r12 # n
    pushq %r13 # x2
    pushq %r14 # A
    pushq %r15 # y_2

    movq %rdi, %r12     # r12 = n
    movq %rdx, %r13     # r13 = x2
    movq %r9,  %r14     # r14 = A
    movq %r8,  %r15     # r15 = y_2

    # Part 2: x2[i] = x2[i] + sum_j(A[j*n+i]*y_2[j])
    # This can be done as matrix-vector product where A is transposed.
    # Memory access for A[j*n+i] depends on both i and j.
    # i is inner loop variable for x2, j is inner loop variable for sum.
    # Standard optimization for transposed access is gathering columns.
    # Or we can change loop order:
    # for j = 0..n:    x2[0..n-1] += Row(j)*y_2[j]
    # This requires x2 to be initialized (it is) and A accessed row-major.

    # Load y_2[j], then loop over i (vectorized row of A).
    # Cast y2[j] vector broadcast.

    movq $0x1, %rax     # Alignment to keep stack 16-byte aligned relative to original Calls
    
    # We need an array to accumulate x2 updates if we swap loops.
    # But we can do: x2_ptr increments.
    # Let's stick to the specified loop structure if possible or swap logic without array.
    # The ask implies standard nested loop summation.
    # A[j*n+i] is row j, column i.
    # If we loop i outer, j inner:
    #   For fixed i, we access A[i], A[n+i], A[2n+i]... stride is n elements (8*n bytes).

    # Outer loop 2 (i)
    movq %r14, %rax     # rax = A base
    xorq %rbx, %rbx

.Louter2_start:
    cmpq %r12, %rbx
    jge .Louter2_end

    xorpd %xmm1, %xmm1  # sum = 0.0
    vpcmpeqd %ymm2, %ymm2, %ymm2 # mask for gathers? not needed if scalar loop.
    
    # Pointer walking for A[j*n+i] is non-contiguous.
    # Nil increments: A + j*n + i.
    # Base = A + 8*i
    # Step = 8*n
    leaq (%r14, %rbx, 8), %rsi  # rsi = &A[0][i]
    movq %r12, %rdi             # rdi = n (loop count)
    movq %r15, %rax             # rax = y_2 base (contiguous load)

    # We can't easily vectorize this inner loop (j) because A accesses are strided.
    # A[j*n+i] is stride n.
    # However, we can unroll slightly or just do scalar loop.
    # Or, transform the problem: loop j outer, i inner.
    # x2[i] += A[j*n+i]*y_2[j]
    # This allows vectorizing i (contiguous A and x2).
    # This requires indexing x2[i] inside loop.
    # Swap the loops for Part 2 to enable vectorization.

    # Part 2 Swapped Logic:
    # xmm0 = y_2[j]
    # Loop i in chunks of 4:
    #   x2[i..] += A[j*n+i..] * y_2[j]

    # Reset for swapped approach
    # We perform compound addition.

    # Loop j = 0 to n
    xorq %rcx, %rcx     # rcx = j
.Louter2_s_j:
    cmpq %r12, %rcx
    jge .Louter2_s_end

    # Load y_2[j]
    vmovsd (%r15, %rcx, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Row offset in A: j * n * 8
    movq %rcx, %rsi
    imulq %r12, %rsi
    leaq (%r14, %rsi, 8), %rsi  # rsi = &A[j][0]

    # Inner loop i over x2 vectorized
    movq %r12, %rdi
    shrq $2, %rdi
    jz .Linner2_scalar_start
    movq %r13, %rax

.Linner2_vec:
    vmovupd (%rax), %ymm0
    vmovupd (%rsi), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm0, %ymm3, %ymm0
    vmovupd %ymm0, (%rax)

    addq $32, %rsi
    addq $32, %rax
    decq %rdi
    jnz .Linner2_vec

.Linner2_scalar_start:
    movq %r12, %rdi
    andq $3, %rdi
    jz .Louter2_s_inc

    # calculate tail offset in x2 and A
    leaq (%r13, %r12, 8), %rax  # x2_end
    subq %rdi, %r12
    leaq (%r13, %r12, 8), %rax
    leaq (%rsi, %r12, 8), %rsi  # Note rsi was incremented in vec loop.
    # Correction: rsi is already valid.
    
    # Actually, to handle tail properly in swapped loop:
    # we need to offset pointers by the vectorized part.
    # Total elements = n. Vec part = (n/4)*4. Tail = n%4.
    # Pointers passed to tail should be original + vec_count*8.
    
    # Reset pointers for tail calculation clarity
    # rsi (A) has advanced. rax (x2) has advanced.
    # We can just use the advanced pointers if we kept them.
    
    vextractf128 $0, %ymm2, %xmm2 # get scalar y_2[j]

.Linner2_tail:
    vmovsd (%rax), %xmm0
    vmovsd (%rsi), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm0, %xmm3, %xmm0
    vmovsd %xmm0, (%rax)
    addq $8, %rsi
    addq $8, %rax
    decq %rdi
    jnz .Linner2_tail

.Louter2_s_inc:
    incq %rcx
    jmp .Louter2_s_j

.Louter2_s_end:
    # Done

    vzeroupper
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    # remove old loop code stub labels to prevent confusion? Not needed for assembly correctness.

    # Restore stack and return
    leaq -40(%rbp), %rsp # restore rsp to before pushes
    popq %rbp
    ret
