.text
.globl trmm
.type trmm, @function

trmm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    # m = %rdi, n = %rsi, alpha = %xmm0, A = %rdx, B = %rcx
    movq  %rdi, %r13
    movq  %rsi, %r14
    movq  %rdx, %r10
    movq  %rcx, %r11

    # Broadcast alpha to ymm15
    movsd %xmm0, %xmm15
    broadcastsd %xmm15, %ymm15

    # Precompute stride for A: m * 8 bytes
    imulq %r13, %r12
    shlq  $3, %r12      # %r12 = m * 8

    # Precompute stride for B: n * 8 bytes
    movq  %r14, %rax
    imulq %r14, %rax    # rax = n*n? No, we need n*8
    # Actually stride_B = n * 8
    movq  %r14, %rax
    shlq  $3, %rax      # %rax = n * 8 (stride for B)

    # n_vec = n / 8
    movq  %r14, %rax
    shrq  $3, %rax      # %rax = n/8
    movq  %rax, %rbp    # %rbp = n/8 (vector chunk count)

    # n_rem = n % 8
    movq  %r14, %rax
    andq  $7, %rax      # %rax = n%8
    movq  %rax, %r15    # %r15 = n%8 (tail count)

    # Outer loop: i from 0 to m-1
    movq  $0, %r12      # %r12 = i (but we need i for A column index, let's use a separate reg)
    # Let's reorganize:
    # %r13 = m
    # %r14 = n
    # %r10 = A base
    # %r11 = B base
    # %r12 = i (outer loop counter)
    # %rbp = n/8
    # %r15 = n%8
    # %rax = n*8 (stride B)
    # %rbx = m*8 (stride A) -- recompute since %r12 was overwritten
    imulq %r13, %rbx
    shlq  $3, %rbx      # %rbx = m * 8

    # Start outer loop
    movq  $0, %r12      # i = 0

.outer_loop:
    cmpq  %r13, %r12
    jge   .done

    # i = %r12
    # We need to process row i of B:
    # For k = i+1 to m-1:
    #     a = A[k][i]
    #     B[i][:] += a * B[k][:]
    # B[i][:] *= alpha

    # Pointers:
    # B_i = B_base + i * (n*8)
    # A_col_i_base = A_base + i (since A[k][i] is at A + k*m + i, for fixed i, as k increments, offset += m*8)

    # Compute B_i pointer
    movq  %r12, %rax
    imulq %r11, %rax    # rax = i * B_base? No, rax = i, then rax *= (n*8)
    # Better: B_i = B_base + i * stride_B
    movq  %r12, %rax
    imulq %rax, %r11    # rax = i * (n*8)
    addq  %r11, %rax    # rax = B_base + i*(n*8)
    movq  %rax, %r8     # %r8 = pointer to B[i][0]

    # For A: A[k][i] for k from i+1 to m-1
    # A[i+1][i] is at A_base + (i+1)*m + i
    # As k increments by 1, offset increases by m*8
    # So A_ptr starts at A_base + (i+1)*m*8 + i*8
    movq  %r12, %rax
    addq  $1, %rax
    imulq %rbx, %rax    # rax = (i+1) * (m*8)
    movq  %r12, %rcx
    shlq  $3, %rcx      # rcx = i*8
    addq  %rcx, %rax    # rax = (i+1)*m*8 + i*8
    addq  %r10, %rax    # rax = A_base + (i+1)*m*8 + i*8
    movq  %rax, %r9     # %r9 = pointer to A[i+1][i]

    # Inner k loop: k from i+1 to m-1
    movq  %r12, %rax
    addq  $1, %rax
    movq  %rax, %r14    # We're reusing %r14, but we need n. Let's save n elsewhere or reload.
    # Actually, let's use a different register for k. We have %r14 = n. Let's reload n from saved value or use another reg.
    # We have %rbp = n/8, %r15 = n%8. We need n for the j-loop tail.
    # Let's save n in %rax before overwriting? Or just reload %r14 from the original argument? No, %r14 was n.
    # Let's use %r14 for k and save n in a different way. Actually, we have %rbx = m*8, and we know m is %r13.
    # Let's just use %r14 for k, and reload n when needed from... we don't have it saved.
    # Better plan: save n in a register we haven't used yet. We used %r8, %r9. Let's use %r14 for k and keep n in %rax.
    # Wait, %rax is used for computations. Let's just reload n from the original %rsi? No, %rsi was n.
    # Actually, the original n is in %rsi. We can just use %rsi throughout for n.
    # Let's restart register usage to avoid confusion.

    # Restart with clearer register plan:
    # %r13 = m
    # %rsi = n (keep n in %rsi)
    # %r10 = A_base
    # %r11 = B_base
    # %r12 = i
    # %rbp = n/8
    # %r15 = n%8
    # %rax = stride_B = n*8
    # %rbx = stride_A = m*8
    # %r8 = B_i pointer
    # %r9 = A_col pointer (current A[k][i])
    # %r14 = k
    # %ymm0-%ymm7: accumulators? No, we load-modify-store for B[i].

    # Let me rewrite the whole thing more carefully.

    # First, let's undo the previous setup and start fresh with a cleaner approach.
    # Actually, let's just continue and be careful.

    # For the j-loop, we need to process B[i][j] and B[k][j] for j=0..n-1.
    # B_i = %r8
    # B_k = B_base + k * stride_B

    # Inner k loop
    .inner_k_loop_setup:
    movq  %r12, %rax
    addq  $1, %rax
    cmpq  %r13, %rax
    jge   .scale_alpha

    # k starts at i+1
    movq  %r12, %r14
    addq  $1, %r14      # %r14 = k

    .inner_k_loop:
    cmpq  %r13, %r14
    jge   .scale_alpha

    # Load a = A[k][i] from %r9
    movsd (%r9), %xmm1

    # Broadcast a to ymm
    broadcastsd %xmm1, %ymm1

    # B_k = B_base + k * stride_B
    movq  %r14, %rax
    imulq %rax, %r11    # rax = k * (n*8)
    addq  %r11, %rax    # rax = B_base + k*(n*8)
    movq  %rax, %r10    # %r10 = B_k pointer (temporarily using %r10, but A_base is in %r10... conflict!)

    # Conflict: %r10 was A_base. Let's use a different register.
    # Let's use %rax directly and not clobber %r10.
    # Actually, let's reload A_base from saved value. We should have saved A_base properly.
    # Let me redo the register allocation properly.

    # I'll rewrite the entire function with proper register allocation.
    jmp .end_of_broken_code
.end_of_broken_code:
    # This is getting too convoluted. Let me write a clean version.
    ret

# Clean implementation
    # I'll provide the clean version below by restarting.

# Actually, let me just write the final clean code directly.
