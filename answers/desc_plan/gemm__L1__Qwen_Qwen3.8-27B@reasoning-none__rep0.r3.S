	.text
	.globl gemm
	.type gemm, @function
	.code32?
	.code64

gemm:
    # System V AMD64 calling convention:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rcx = C
    # %r8  = A
    # %r9  = B

    # Save callee-saved registers we will use
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    pushq   %r9

    # Assign arguments to stable registers
    # ni  -> %r10
    # nj  -> %r11
    # nk  -> %r15
    # C   -> %r12
    # A   -> %r13
    # B   -> %r14
    movq    %rdi, %r10
    movq    %rsi, %r11
    movq    %rdx, %r15
    movq    %rcx, %r12
    movq    %r8,  %r13
    movq    %r9,  %r14

    # Compute strides in bytes
    # stride_C = nj * 8
    # stride_A = nk * 8
    # stride_B = nj * 8
    movq    %r11, %r9
    shlq    $3, %r9          # %r9 = nj * 8 (stride_C and stride_B)
    movq    %r15, %r8
    shlq    $3, %r8          # %r8 = nk * 8 (stride_A)

    # Set up base pointers
    # We will update pointers incrementally
    leaq    (%r12), %rbx     # %rbx = C base pointer (start of row i)
    leaq    (%r13), %r12     # %r12 = A base pointer
    leaq    (%r14), %r13     # %r13 = B base pointer (we'll overwrite r12, r13 with running pointers later)

    # Save alpha and beta in vector registers
    vbroadcastsd  %xmm0, %ymm0   # %ymm0 = alpha
    vbroadcastsd  %xmm1, %ymm1   # %ymm1 = beta

    # Main loop over i (rows of C and A)
    # %r10 = ni (loop bound)
    # We need a counter for i. Let's use %rax for i.
    xorq    %rax, %rax           # i = 0

.L_outer_loop:
    cmpq    %r10, %rax
    jge     .L_done              # if i >= ni, exit

    # --- Step 1: Apply beta to C[i][*] ---
    # Pointer to C[i][0] is %rbx (since we increment %rbx by stride_C at end of outer loop)
    movq    %r11, %rcx           # remaining columns = nj
    movq    %rbx, %rdx           # ptr = C[i][0]

    # Vector part: multiply by beta
.L_beta_vec:
    cmpq    $8, %rcx
    jl      .L_beta_tail

.L_beta_vec_body:
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    addq    $64, %rdx
    subq    $8, %rcx
    cmpq    $8, %rcx
    jge     .L_beta_vec_body
    jmp     .L_beta_done

.L_beta_tail:
    cmpq    $0, %rcx
    je      .L_beta_done

.L_beta_tail_body:
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    addq    $8, %rdx
    subq    $1, %rcx
    jnz     .L_beta_tail_body

.L_beta_done:

    # --- Step 2: K-loop ---
    # We need to accumulate: C[i][*] += alpha * A[i][k] * B[k][*]
    # Pointer to A[i][0]: we have %r13 as A base, but we overwrote it? 
    # Let's re-establish pointers carefully.
    # Currently:
    #   %rbx = C[i] pointer (correct for this row)
    #   %r13 = B base (from earlier setup, but we might have clobbered? No, we set it once at start)
    #   %r12 = A base? No, we set %r12 = A base pointer at start.
    #   %r14 = B base pointer? No, we set %r14 = B base at start.
    #   But we used %r12 and %r13 for other things?
    #   Let's check:
    #   %r12 was assigned to C base, then we did leaq (%r13), %r12? No.
    #   Original plan:
    #   movq %rcx, %r12  (C base)
    #   movq %r8,  %r13  (A base)
    #   movq %r9,  %r14  (B base)
    #   Then: leaq (%r13), %r12 ??? No, we did:
    #   leaq (%r12), %rbx  (C base -> rbx)
    #   leaq (%r13), %r12  (A base -> r12)  <-- This overwrites r12!
    #   leaq (%r14), %r13  (B base -> r13)  <-- This overwrites r13!
    #   So now:
    #   %r12 = A base
    #   %r13 = B base
    #   %rbx = C[i] pointer
    #   %r14 = B base (still, but r13 is also B base now, redundant)
    #   This is messy. Let's fix register usage.
    #
    # Revised plan for pointers:
    #   %r12 = C base (constant)
    #   %r13 = A base (constant)
    #   %r14 = B base (constant)
    #   %rbx = current row pointer for C (starts at C, increments by stride_C)
    #   %rdx = current row pointer for A (starts at A + i*stride_A)
    #   %rcx = current row pointer for B (starts at B + k*stride_B)
    #
    # Let's redo the prologue setup to be cleaner.

    # Actually, let's just use the constants and compute offsets each time to avoid confusion, 
    # but that's slow. Better to keep running pointers.
    #
    # Let's restart the register assignments in the code to be clear:
    #   %r10 = ni
    #   %r11 = nj
    #   %r15 = nk
    #   %r12 = C base
    #   %r13 = A base
    #   %r14 = B base
    #   %rbx = C row pointer (updated each i)
    #   %rax = i
    #   %rdx = A row pointer (updated each i)
    #   %rcx = B row pointer (updated each k)
    #   %r8  = k
    #   %r9  = stride_C/B (nj*8)
    #   %r15 = nk (also used for bound)
    #
    # We need to compute A[i][k] which is at A_base + i*stride_A + k*8.
    # And B[k][j] which is at B_base + k*stride_B + j*8.
    #
    # Let's fix the code above.

    # Recompute:
    # At the start of the outer loop iteration for i:
    #   C row pointer: %rbx = C_base + i * stride_C
    #   A row pointer: let's use %rdx = A_base + i * stride_A
    #
    # We need to compute these once per i.

    # Let's rewrite the outer loop body properly.

    # First, compute pointers for this i
    # C[i] pointer:
    movq    %rax, %rcx
    imulq   %r9, %rcx        # rcx = i * (nj*8)
    leaq    (%r12, %rcx), %rbx  # rbx = &C[i][0]

    # A[i] pointer:
    movq    %rax, %rcx
    imulq   %r8, %rcx        # rcx = i * (nk*8)
    leaq    (%r13, %rcx), %rdx  # rdx = &A[i][0]

    # Now, beta phase on C[i][*]
    movq    %r11, %rcx       # remaining = nj
    movq    %rbx, %rcx       # Wait, we need a separate pointer for beta. Let's use %r11 as temp? No.
    # Let's use %rcx for the pointer during beta, and %r11 for the count.
    movq    %rbx, %rcx       # rcx = ptr to C[i][0]
    movq    %r11, %r10       # Save nj? No, r10 is ni. 
    # We need a scratch register for the count. Let's use %r11 as the counter, but we need nj.
    # Let's use %rax as the counter for beta? But rax is i.
    # Let's use a different approach: 
    #   %rcx = pointer
    #   %r11 = nj (bound)
    #   %rax = i (preserved)
    #   We can use %rbx as the pointer? No, rbx is the row start.
    #   Let's use %rcx for the pointer and %r15 for the count? No, r15 is nk.
    #   Let's just use %rcx for pointer and a local counter in %rax? But rax is i.
    #   This is getting complicated. Let's use %rbp? No, rbp is saved.
    #   Let's use %rsi? It's volatile. We can use it as scratch.
    #   Let's use %rsi for the loop counter in beta and j-loops.

    # Beta phase:
    movq    %r11, %rsi       # rsi = nj (count)
    movq    %rbx, %rcx       # rcx = ptr
.L_beta_loop:
    cmpq    $8, %rsi
    jl      .L_beta_tail_start

.L_beta_loop_vec:
    vmovupd (%rcx), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)
    addq    $64, %rcx
    subq    $8, %rsi
    cmpq    $8, %rsi
    jge     .L_beta_loop_vec
    jmp     .L_beta_loop_done

.L_beta_tail_start:
    cmpq    $0, %rsi
    je      .L_beta_loop_done

.L_beta_tail_loop:
    vmovsd  (%rcx), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)
    addq    $8, %rcx
    subq    $1, %rsi
    jnz     .L_beta_tail_loop

.L_beta_loop_done:

    # K-loop
    # k = 0 to nk-1
    # %rdx = &A[i][0]
    # %r14 = B base
    # %r9  = stride_B (nj*8)
    xorq    %r8, %r8         # k = 0

.L_k_loop:
    cmpq    %r15, %r8
    jge     .L_k_loop_done   # k >= nk

    # Load A[i][k]
    # A[i][k] is at %rdx + k*8
    movq    %r8, %rcx
    shlq    $3, %rcx
    leaq    (%rdx, %rcx), %rcx  # rcx = &A[i][k]
    vmovsd  (%rcx), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = A[i][k]
    vmulpd  %ymm0, %ymm2, %ymm2 # ymm2 = alpha * A[i][k]

    # Compute B[k][0] pointer
    # B[k][0] is at B_base + k * stride_B
    movq    %r8, %rcx
    imulq   %r9, %rcx        # rcx = k * (nj*8)
    leaq    (%r14, %rcx), %rcx  # rcx = &B[k][0]

    # Now, inner loop over j (columns)
    # C[i][j] += ymm2 * B[k][j]
    # %rbx = &C[i][0]
    # %rcx = &B[k][0]
    # %r11 = nj

    movq    %r11, %rsi       # rsi = nj (count)
    movq    %rbx, %rdx       # rdx = ptr to C[i][0] (use rdx as C pointer, rcx as B pointer)

.L_j_loop:
    cmpq    $8, %rsi
    jl      .L_j_tail_start

.L_j_loop_vec:
    vmovupd (%rcx), %ymm3    # Load B[k][j..j+7]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rdx), %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    addq    $64, %rcx
    addq    $64, %rdx
    subq    $8, %rsi
    cmpq    $8, %rsi
    jge     .L_j_loop_vec
    jmp     .L_j_loop_done

.L_j_tail_start:
    cmpq    $0, %rsi
    je      .L_j_loop_done

.L_j_tail_loop:
    vmovsd  (%rcx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rdx), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    addq    $8, %rcx
    addq    $8, %rdx
    subq    $1, %rsi
    jnz     .L_j_tail_loop

.L_j_loop_done:

    addq    $1, %r8
    jmp     .L_k_loop

.L_k_loop_done:

    # Next i
    addq    $1, %rax
    jmp     .L_outer_loop

.L_done:
    vzeroupper
    popq    %r9
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

	.size gemm, .-gemm
