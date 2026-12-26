.text
.globl mm2
.type mm2, @function

mm2:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V):
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = alpha (double)
    # %r9  = beta (double)
    # %r10 = tmp
    # %r11 = A
    # %r12 = B
    # %r13 = C
    # %r14 = D

    # Save arguments to memory since we'll overwrite registers
    movq %rdi, -8(%rsp)     # ni
    movq %rsi, -16(%rsp)    # nj
    movq %rdx, -24(%rsp)    # nk
    movq %rcx, -32(%rsp)    # nl
    movq %r10, -40(%rsp)    # tmp
    movq %r11, -48(%rsp)    # A
    movq %r12, -56(%rsp)    # B
    movq %r13, -64(%rsp)    # C
    movq %r14, -72(%rsp)    # D

    # Load alpha and beta into xmm registers
    movq -40(%rsp), %r10    # tmp pointer
    movq -48(%rsp), %r11    # A pointer
    movq -56(%rsp), %r12    # B pointer
    movq -64(%rsp), %r13    # C pointer
    movq -72(%rsp), %r14    # D pointer

    # We need to save alpha and beta before they get clobbered
    # alpha was in %r8 (passed as double, in xmm1? No, in System V for x86-64,
    # floating point args go in xmm registers. Let me check.
    # Actually for System V AMD64 ABI:
    # - Integer args: rdi, rsi, rdx, rcx, r8, r9
    # - Floating point args: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
    # The function signature has 4 integers (ni, nj, nk, nl) and 4 doubles (alpha, beta) + 5 pointers
    # Wait, let me recount:
    # ni, nj, nk, nl (4 integers)
    # alpha, beta (2 doubles)
    # tmp, A, B, C, D (5 pointers)
    # Total: 4 integers + 2 floats + 5 pointers = 11 args
    # In System V:
    # Integers go in: rdi, rsi, rdx, rcx, r8, r9 (6 available)
    # Floats go in: xmm0, xmm1 (first 2)
    # Pointers are treated as integers
    #
    # So the mapping is:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # r8 = tmp (pointer)
    # r9 = A (pointer)
    # xmm0 = alpha
    # xmm1 = beta
    # Then the remaining pointers go on stack: B, C, D
    #
    # Wait, let me re-read the problem. The function is:
    # void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, 
    #          double *tmp, const double *A, const double *B, const double *C, double *D)
    #
    # Parameters in order:
    # 1. ni (long) -> rdi
    # 2. nj (long) -> rsi
    # 3. nk (long) -> rdx
    # 4. nl (long) -> rcx
    # 5. alpha (double) -> xmm0
    # 6. beta (double) -> xmm1
    # 7. tmp (double*) -> r8
    # 8. A (const double*) -> r9
    # 9. B (const double*) -> stack+0
    # 10. C (const double*) -> stack+8
    # 11. D (double*) -> stack+16
    #
    # Let me save these properly

    # Save the floating point args
    movsd %xmm0, -80(%rsp)   # alpha
    movsd %xmm1, -88(%rsp)   # beta

    # Save remaining args from stack
    movq 8(%rsp), %r12       # B (stack+0 relative to saved rbp? Let me be careful)
    # After push %rbp, %rsp points to saved rbp. The caller's args are at (%rsp + 8) etc.
    # Wait, I pushed %rbp and then other regs. Let me redo this more carefully.

    # Let me restart with a cleaner approach
    # First, I'll allocate a red zone / save area properly

    # Actually, let me just save all incoming args properly at the start
    # The pushes I did: rbp, rbx, r12, r13, r14, r15
    # So %rsp has moved by 48 bytes (6 * 8)
    # The original %rsp (before function entry) had the caller's stack.
    # In System V, after the function prologue, the args on stack are at %rsp + 8*N where N accounts for pushes
    #
    # Let me think again. At function entry:
    # %rsp points to the return address? No, in Linux x86-64, the return address is at (%rsp)
    # The stack args start at 8(%rsp)
    #
    # After: pushq %rbp; pushq %rbx; pushq %r12; pushq %r13; pushq %r14; pushq %r15
    # We've pushed 6 registers, so %rsp moved by 48
    # The return address is now at 48(%rsp)
    # The first stack arg (B) is at 56(%rsp)
    # The second stack arg (C) is at 64(%rsp)
    # The third stack arg (D) is at 72(%rsp)

    # But I already saved some things with negative offsets from %rsp. Let me redo this cleanly.

    # Pop everything back and redo
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp

    # Clean start
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp        # align and extra space

    # Now:
    # Original %rsp (at entry) = current %rsp + 16 + 40 = %rsp + 56
    # Return address at entry: %rbp + 8 (since we did push rbp, mov rsp,rbp, then 5 pushes + sub 16)
    # Let me just use %rbp for indexing
    # After push %rbp, %rbp points to original %rsp
    # Then 5 more pushes: rbx, r12, r13, r14, r15
    # So current %rsp = %rbp - 40 - 16 = %rbp - 56
    #
    # Stack args from original entry:
    # B was at 8(%rbp)   (first stack arg)
    # C was at 16(%rbp)  (second stack arg)
    # D was at 24(%rbp)  (third stack arg)

    # Save all args
    movq %rdi,  -8(%rbp)    # ni
    movq %rsi,  -16(%rbp)   # nj
    movq %rdx,  -24(%rbp)   # nk
    movq %rcx,  -32(%rbp)   # nl
    movsd %xmm0, -40(%rbp)  # alpha
    movsd %xmm1, -48(%rbp)  # beta
    movq %r8,   -56(%rbp)   # tmp
    movq %r9,   -64(%rbp)   # A
    movq 8(%rbp),  -72(%rbp)    # B
    movq 16(%rbp), -80(%rbp)    # C
    movq 24(%rbp), -88(%rbp)    # D

    # Now load into working registers
    movq -56(%rbp), %r10    # tmp
    movq -64(%rbp), %r11    # A
    movq -72(%rbp), %r12    # B
    movq -80(%rbp), %r13    # C
    movq -88(%rbp), %r14    # D
    movsd -40(%rbp), %xmm7  # alpha
    movsd -48(%rbp), %xmm6  # beta

    # ============================================================
    # Part 1: tmp = alpha * A * B
    # ============================================================
    # Loop i from 0 to ni-1
    movq $0, %rcx
.L1_i:
    movq -8(%rbp), %rax
    cmpq %rcx, %rax
    jge .L1_i_end

    # A_row = A + i * nk * 8
    movq -24(%rbp), %rax
    imulq %rcx, %rax
    leaq (%r11, %rax, 8), %rax
    movq %rax, -96(%rbp)    # save A_row

    # tmp_row = tmp + i * nj * 8
    movq -16(%rbp), %rax
    imulq %rcx, %rax
    leaq (%r10, %rax, 8), %rax
    movq %rax, -104(%rbp)   # save tmp_row

    # Loop j from 0 to nj-1
    movq $0, %rdx
.L1_j:
    movq -16(%rbp), %rax
    cmpq %rdx, %rax
    jge .L1_j_end

    # tmp_ij = tmp_row + j * 8
    movq -104(%rbp), %rax
    leaq (%rax, %rdx, 8), %r15

    # Accumulate: acc = 0
    xorpd %xmm0, %xmm0

    # Loop k from 0 to nk-1
    movq $0, %rsi
.L1_k:
    movq -24(%rbp), %rax
    cmpq %rsi, %rax
    jge .L1_k_end

    # Load A[i][k] = A_row + k * 8
    movq -96(%rbp), %rax
    leaq (%rax, %rsi, 8), %rax
    movsd (%rax), %xmm1

    # Load B[k][j] = B + k * nj * 8 + j * 8
    movq -16(%rbp), %rax
    imulq %rsi, %rax
    leaq (%r12, %rax, 8), %rax
    leaq (%rax, %rdx, 8), %rax
    movsd (%rax), %xmm2

    # acc += alpha * A[i][k] * B[k][j]
    mulsd %xmm1, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm0

    addq $1, %rsi
    jmp .L1_k
.L1_k_end:
    movsd %xmm0, (%r15)

    addq $1, %rdx
    jmp .L1_j
.L1_j_end:
    addq $1, %rcx
    jmp .L1_i
.L1_i_end:

    # ============================================================
    # Part 2: D = beta * D + tmp * C
    # ============================================================
    # Loop i from 0 to ni-1
    movq $0, %rcx
.L2_i:
    movq -8(%rbp), %rax
    cmpq %rcx, %rax
    jge .L2_i_end

    # tmp_row = tmp + i * nj * 8
    movq -16(%rbp), %rax
    imulq %rcx, %rax
    leaq (%r10, %rax, 8), %rax
    movq %rax, -104(%rbp)   # save tmp_row

    # Loop j from 0 to nl-1
    movq $0, %rdx
.L2_j:
    movq -32(%rbp), %rax
    cmpq %rdx, %rax
    jge .L2_j_end

    # D_ij = D + i * nl * 8 + j * 8
    movq -32(%rbp), %rax
    imulq %rcx, %rax
    leaq (%r14, %rax, 8), %rax
    leaq (%rax, %rdx, 8), %rax
    movq %rax, -96(%rbp)    # save D_ij

    # Load D[i][j] and multiply by beta
    movq -96(%rbp), %rax
    movsd (%rax), %xmm0
    mulsd %xmm6, %xmm0

    # Loop k from 0 to nj-1
    movq $0, %rsi
.L2_k:
    movq -16(%rbp), %rax
    cmpq %rsi, %rax
    jge .L2_k_end

    # Load tmp[i][k] = tmp_row + k * 8
    movq -104(%rbp), %rax
    leaq (%rax, %rsi, 8), %rax
    movsd (%rax), %xmm1

    # Load C[k][j] = C + k * nl * 8 + j * 8
    movq -32(%rbp), %rax
    imulq %rsi, %rax
    leaq (%r13, %rax, 8), %rax
    leaq (%rax, %rdx, 8), %rax
    movsd (%rax), %xmm2

    # acc += tmp[i][k] * C[k][j]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    addq $1, %rsi
    jmp .L2_k
.L2_k_end:

    # Store back to D[i][j]
    movq -96(%rbp), %rax
    movsd %xmm0, (%rax)

    addq $1, %rdx
    jmp .L2_j
.L2_j_end:
    addq $1, %rcx
    jmp .L2_i
.L2_i_end:

    # Epilogue
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
