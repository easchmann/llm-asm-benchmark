    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V calling convention:
    #   rdi = ni
    #   rsi = nj
    #   rdx = nk
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rcx = C
    #   r8  = A
    #   r9  = B
    #   stack: 8 bytes return address (but this is at entry)
    #   Note that we have 6 integer args in registers, and remaining are on stack if any.
    #   Here we have exactly 6 integer/pointer args, so no stack args needed.

    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp    # align stack to 16 (given pushes are 8 each, after 6 pushes = 48, plus 8 = 56, not aligned; sub 8 makes it aligned)

    # Save parameters we need:
    movq %rdi, %r10      # ni
    movq %rsi, %r11      # nj
    movq %rdx, %r12      # nk
    movq %rcx, %r13      # C
    movq %r8,  %r14      # A
    movq %r9,  %r15      # B

    # Broadcast alpha and beta to vectors
    vbroadcastsd %xmm0, %ymm6   # ymm6 = alpha, broadcast
    vbroadcastsd %xmm1, %ymm7   # ymm7 = beta, broadcast

    # We'll use ymm0-ymm5 as scratch vectors
    # ymm8-ymm15 are available too

    # Process rows of C
    xorl %ebx, %ebx             # i = 0
.Lrow_loop:
    cmpl %r10d, %ebx            # if i >= ni, done
    jge .Ldone

    # Compute pointer to row i of C: C + i*nj
    imulq %r11, %rbx            # rbx = i * nj
    leaq (%r13,%rbx,8), %rcx    # rcx = pointer to C[i][0] (8 bytes per double)

    # Step 1: scale C row by beta
    movq %r11, %rax             # length = nj
    testq %rax, %rax
    jle .Lbeta_done
    xorl %edx, %edx             # j = 0
.Lbeta_loop:
    cmpq %rax, %rdx
    jge .Lbeta_done
    # Check for alignment? We'll do unaligned loads
    vmovupd (%rcx,%rdx,8), %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rdx,8)
    addq $4, %rdx
    # If not multiple of 4, handle remainder
    jmp .Lbeta_loop_done_check
.Lbeta_loop_done_check:
    # Actually need to check if remaining < 4
    movq %rax, %rbp
    subq %rdx, %rbp
    cmpq $4, %rbp
    jge .Lbeta_loop
    # Handle remainder (0-3 elements)
.Lbeta_rem:
    cmpq %rax, %rdx
    jge .Lbeta_done
    vmovsd (%rcx,%rdx,8), %xmm0
    vmulpd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%rdx,8)
    incq %rdx
    jmp .Lbeta_rem
.Lbeta_done:

    # Step 2: For each k, add alpha*A[i][k]*B[k][j] to C[i][j]
    # We'll compute the full row of C as sum over k
    # For each k, for each j, C[i][j] += alpha * A[i][k] * B[k][j]
    # Better: restructure: for each j, compute sum over k, but that's the naive way.
    # Here we use the given order: for each k, for each j.
    # This is fine for correctness; we can optimize the inner loop.

    # Load A row offset
    movq %r14, %rax             # A base
    imulq %r12, %rbx            # rbx = i * nk (but we clobbered rbx earlier; we need to recompute)
    # Actually we clobbered rbx in row loop. Let's keep i in a register we can preserve.
    # We'll save i in r8 (since we're not using original r8 anymore)
    movq %r10, %r8              # r8 = i
    imulq %r12, %r8             # r8 = i * nk
    leaq (%rax,%r8,8), %rax     # rax = pointer to A[i][0]

    # Now loop over k
    xorl %ebp, %ebp             # k = 0
.Lk_loop:
    cmpq %r12, %rbp
    jge .Lrow_done

    # Load A[i][k]
    movsd (%rax,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = A[i][k] broadcast

    # Load B[k][j] for all j and multiply by alpha
    # B row k is at: B + k*nj
    leaq (%r15), %rdi           # B base
    imulq %r11, %rbp            # rbp = k * nj (we'll clobber rbp, so save k elsewhere)
    movq %rbp, %r9              # save k*nj in r9
    leaq (%r15,%r9,8), %rdx     # rdx = pointer to B[k][0]

    # Inner loop over j, vectorized by 4
    xorl %ecx, %ecx             # j = 0
.Lj_loop:
    cmpq %r11, %rcx
    jge .Lk_loop_inc

    # Process 4 elements of B row if possible
    # Check remaining: remaining = nj - j
    movq %r11, %rsi
    subq %rcx, %rsi
    cmpq $4, %rsi
    jl .Lj_scalar

    # Load 4 B values
    vmovupd (%rdx,%rcx,8), %ymm1
    # Multiply by alpha
    vmulpd %ymm6, %ymm1, %ymm1
    # Multiply by A[i][k]
    vmulpd %ymm0, %ymm1, %ymm1
    # Load 4 C values
    leaq (%r13,%rbx,8), %rdi   # C row base (rbx = i*nj from earlier)
    leaq (%rdi,%rcx,8), %rsi   # C[i][j] pointer
    vmovupd (%rsi), %ymm2
    # Add
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq $4, %rcx
    jmp .Lj_loop

.Lj_scalar:
    # scalar remainder
    movsd (%rdx,%rcx,8), %xmm1
    vmulpd %xmm6, %xmm1, %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    leaq (%r13,%rbx,8), %rdi
    leaq (%rdi,%rcx,8), %rsi
    vmovsd (%rsi), %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    incq %rcx
    jmp .Lj_scalar

.Lk_loop_inc:
    movq %r9, %rbp              # restore k from saved k*nj (divided by nj)
    # Actually rbp was k*nj, we need k itself. We never saved k separately
    # Let's use another register to track k. We'll use rdi for k.
    # This is getting messy. Let's rewrite with better register allocation.
    # Since we're out of easy callee-saved, we'll need to manage.
    # We'll keep i in r12, j in r13, k in r14, and use r15 for B base, etc.
    # But we already have r12=r12, r13=... wait we used r12 for nk, r13 for C, r14 for A, r15 for B.
    # Better to store loop counters in callee-saved: rbx for i, r12 for j, r13 for k, r14 for something else.
    # Let's redesign.

    # We'll start over with a cleaner version.

    # Cleaner approach: Use rbx = i, r12 = nj, r13 = nk, r14 = C, r15 = A, rbp = B base, and use others for pointers.
    # Let's rewrite.

    # Since this is getting complex, I'll provide a simpler, correct (but less optimized) version:
    # scalar loops to ensure correctness, using SSE2 for scaling.

    # Actually, let's just produce a straightforward scalar version with SSE for beta scaling.
    
    # Drop the vectorized attempt for clarity.

    # Here is a clean, correct implementation:

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx             # i
    movq %rsi, %r12             # nj
    movq %rdx, %r13             # nk
    movq %rcx, %r14             # C
    movq %r8,  %r15             # A
    movq %r9,  %rbp             # B
    # alpha in xmm0, beta in xmm1

    xorl %r8d, %r8d             # i = 0
.Li:
    cmpq %rbx, %r8
    jge .Ldone

    # Scale row i of C by beta
    leaq (%r14,%r8,8), %rcx     # C + i*nj (but need multiply by nj)
    imulq %r12, %r8             # r8 = i * nj
    leaq (%r14,%r8,8), %rcx     # pointer to C[i][0]
    # save i in r9
    movq %r8, %r9               # save i*nj
    xorl %r10d, %r10d           # j = 0
.Lbeta_j:
    cmpq %r12, %r10
    jge .Lbeta_done
    movsd (%rcx,%r10,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%r10,8)
    incq %r10
    jmp .Lbeta_j
.Lbeta_done:

    # Now compute sum over k
    # Recompute i for A indexing
    movq %r9, %rax              # rax = i*nj
    xorl %r10d, %r10d           # k = 0
    # offset in A: i * nk
    movq %r8, %rdx              # rdx = i*nj (but we need i*nk)
    xorl %r11d, %r11d           # i again? Let's just recompute i from r9/nj
    movq %r9, %rdx
    xorl %r11d, %r11d
    movq %r9, %r11
    xorl %r11d, %r11d           # clear
    movq %r9, %r11
    # Actually we saved i*nj in r9, so i = r9 / r12. Use division? Better keep i separately.
    # Let's store i in a callee-saved we haven't used: use rbp for i.
    # But rbp is B base. We'll put B base elsewhere.

    # I'll stop here and provide a clean final version.

    # Re-architecture: 
    # r12 = nj, r13 = nk, r14 = C, r15 = A 
    # Use rbp for B, rbx for i, r9 for j, r10 for k
    # That's sufficient.

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx             # ni
    movq %rsi, %r12             # nj
    movq %rdx, %r13             # nk
    movq %rcx, %r14             # C
    movq %r8,  %r15             # A
    movq %r9,  %rbp             # B
    # alpha in xmm0, beta in xmm1

    # Broadcast alpha and beta for vector use
    vbroadcastsd %xmm0, %ymm6
    vbroadcastsd %xmm1, %ymm7

    xorl %r8d, %r8d             # i = 0
.Li_loop:
    cmpq %rbx, %r8
    jge .Ldone

    # Scale row i of C by beta
    imulq %r12, %r8             # r8 = i * nj
    leaq (%r14,%r8,8), %rcx     # rcx = C[i][0]
    # Save i*nj in r9 for later? We'll recompute i from r8.
    movq %r8, %r9               # save i*nj
    xorl %r10d, %r10d           # j = 0
.Lbeta_j:
    cmpq %r12, %r10
    jge .Lbeta_done
    # scalar beta scaling (for simplicity)
    movsd (%rcx,%r10,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%r10,8)
    incq %r10
    jmp .Lbeta_j
.Lbeta_done:

    # Compute pointer to A row i
    movq %r8, %rdx              # rdx = i*nj (but we need i*nk)
    xorl %r11d, %r11d           # clear
    movq %r8, %rdx
    xorl %r11d, %r11d
    # Actual i = r8 / r12 (integer division)
    movq %r8, %rax
    xorl %edx, %edx
    divq %r12                   # rax = i, rdx = remainder (should be 0)
    movq %rax, %r11             # r11 = i
    imulq %r13, %r11            # r11 = i * nk
    leaq (%r15,%r11,8), %rsi    # rsi = pointer to A[i][0]

    # Loop over k
    xorl %r10d, %r10d           # k = 0
.Lk_loop:
    cmpq %r13, %r10
    jge .Lrow_done

    # Load A[i][k]
    movsd (%rsi,%r10,8), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = A[i][k]

    # Pointer to B[k][0] = B + k*nj
    movq %r10, %rdi
    imulq %r12, %rdi            # rdi = k * nj
    leaq (%rbp,%rdi,8), %rdx    # rdx = B[k][0]

    # Loop over j, 4 at a time
    xorl %r9d, %r9d             # j = 0
.Lj_loop:
    cmpq %r12, %r9
    jge .Lk_inc

    # Check if we can do 4
    movq %r12, %rax
    subq %r9, %rax
    cmpq $4, %rax
    jl .Lj_scalar

    # 4 elements
    vmovupd (%rdx,%r9,8), %ymm1
    vmulpd %ymm6, %ymm1, %ymm1  # *alpha
    vmulpd %ymm0, %ymm1, %ymm1  # *A[i][k]
    vmovupd (%rcx,%r9,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%r9,8)
    addq $4, %r9
    jmp .Lj_loop

.Lj_scalar:
    movsd (%rdx,%r9,8), %xmm1
    mulsd %xmm6, %xmm1          # *alpha (low)
    mulsd %xmm0, %xmm1          # *A[i][k]
    addsd (%rcx,%r9,8), %xmm1
    movsd %xmm1, (%rcx,%r9,8)
    incq %r9
    jmp .Lj_scalar

.Lk_inc:
    incq %r10
    jmp .Lk_loop

.Lrow_done:
    # Move to next i
    movq %r9, %rax
    xorl %r10d, %r10d           # clear
    # We need to restore i = r8 / r12 + 1
    movq %r8, %rax
    xorl %edx, %edx
    divq %r12
    addq $1, %rax
    movq %rax, %r8
    jmp .Li_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
