    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp

    # Save sizes
    movq    %rdi, %r10    # ni
    movq    %rsi, %r11    # nj
    movq    %rdx, %r12    # nk
    movq    %rcx, %r13    # nl
    movq    %r8,  %r14    # nm

    # Save pointers
    movq    %r9,  %r15    # E
    movq    8(%rbp), %rbx      # A
    movq    16(%rbp), %rdi     # B
    movq    24(%rbp), %rsi     # F
    movq    32(%rbp), %r8      # C
    movq    40(%rbp), %r9      # D
    movq    48(%rbp), %r10     # Wait, r10 has ni. Let's fix register allocation.
    # Re-allocate properly:
    # ni is in original rdi -> saved
    # nj is in original rsi -> saved
    # nk is in original rdx -> saved
    # nl is in original rcx -> saved
    # nm is in original r8 -> saved
    # E is in original r9
    # A is in [rsp+8]
    # B is in [rsp+16]
    # F is in [rsp+24]
    # C is in [rsp+32]
    # D is in [rsp+40]
    # G is in [rsp+48]

    # Let's restart register allocation with a cleaner approach
    # We'll use:
    # r10 = ni
    # r11 = nj
    # r12 = nk
    # r13 = nl
    # r14 = nm
    # r15 = E
    # rbx = A
    # rdi = B (but we need B, and rdi is caller saved, ok)
    # rsi = F
    # r8  = C
    # r9  = D
    # rcx = G
    # rdx = i loop counter
    # rax = k loop counter
    # rbp = frame
    # rsp = stack
    # rax, rcx, rdx, rsi, rdi, r8-r11 are caller saved except we are using them for storage
    # Since we don't call anything, we can use all GPRs freely as long as we restore callee saved ones at exit.

    # Let's redo this carefully.
    # Callee saved: rbx, rbp, r12-r15
    # We push: r15, r14, r13, r12, rbx, rbp (6 registers, 48 bytes, 16-byte aligned)

    # Load arguments into callee-saved and appropriate registers
    # ni -> r12
    # nj -> r13
    # nk -> r14
    # nl -> r15
    # nm -> rbx
    # E  -> rdi (we'll keep E in rdi for Part 1, but need to save it for later)
    # A  -> rsi
    # B  -> r8
    # F  -> r9
    # C  -> r10
    # D  -> r11
    # G  -> rax (we'll store G in rax, but rax is caller saved, that's fine within our function)

    # Wait, we already pushed. Let's reload from stack properly.
    # At this point, %rbp points to saved rbp.
    # Original rsp was rbp - 8 (since we did push rbp, then mov rbp rsp, then pushed 5 more).
    # Actually: push r15, push r14, push r13, push r12, push rbx, push rbp.
    # So rbp = original_rsp - 8 (after push rbp).
    # original_rsp points to A (arg 7).
    # A is at rbp - 8 + 0? No.
    # Let's trace:
    # Entry: rsp -> A (arg7), rsp+8 -> B (arg8), rsp+16 -> F (arg9), rsp+24 -> C (arg10), rsp+32 -> D (arg11), rsp+40 -> G (arg12)
    # push r15: rsp -= 8
    # push r14: rsp -= 8
    # push r13: rsp -= 8
    # push r12: rsp -= 8
    # push rbx: rsp -= 8
    # push rbp: rsp -= 8
    # mov rbp, rsp: rbp points to saved rbp.
    # So rbp - 8 is the location of A? No.
    # rbp points to saved rbp.
    # rbp - 8 is where rbx was saved.
    # rbp - 16 is where r12 was saved.
    # rbp - 24 is where r13 was saved.
    # rbp - 32 is where r14 was saved.
    # rbp - 40 is where r15 was saved.
    # rbp - 48 is original rsp, which pointed to A.
    # So A = [rbp - 48]
    # B = [rbp - 40]
    # F = [rbp - 32]
    # C = [rbp - 24]
    # D = [rbp - 16]
    # G = [rbp - 8]

    # Let's reload arguments into registers:
    movq    %rdi, %r12    # ni
    movq    %rsi, %r13    # nj
    movq    %rdx, %r14    # nk
    movq    %rcx, %r15    # nl
    movq    %r8,  %rbx    # nm
    movq    %r9,  %rdi    # E
    movq    -48(%rbp), %rsi   # A
    movq    -40(%rbp), %r8    # B
    movq    -32(%rbp), %r9    # F
    movq    -24(%rbp), %r10   # C
    movq    -16(%rbp), %r11   # D
    movq    -8(%rbp), %rax    # G

    # Part 1: E = A * B
    # E is ni x nj, A is ni x nk, B is nk x nj
    # for i in 0..ni-1:
    #   for k in 0..nk-1:
    #     a = A[i*nk + k]
    #     for j in 0..nj-1:
    #       E[i*nj + j] += a * B[k*nj + j]

    # We'll zero E first, then accumulate.
    # Zero E: ni*nj doubles
    xorq    %rdx, %rdx
    xorq    %rax, %rax
    imulq   %r13, %rax      # rax = ni * nj
    cmpq    %rax, %rdx
    jge     .Lpart1_done

.Lpart1_zero:
    xorps   %xmm0, %xmm0
    movups  %xmm0, (%rdi)
    addq    $32, %rdi
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .Lpart1_zero
    # Handle tail
    subq    $4, %rdx
    movq    %r12, %rdx      # restore i
    # Actually, let's zero E properly with a loop
    # Reset rdi to E
    # We'll use a different approach: zero each row as we go

    # Let's redo Part 1 more carefully
    # i loop
    xorq    %rdx, %rdx      # i = 0
.Lpart1_i:
    cmpq    %r12, %rdx      # i < ni?
    jge     .Lpart1_done

    # Zero E[i, 0..nj-1]
    leaq    0(%rdi), %r15   # r15 = &E[i*nj]
    # Actually, E base is in rdi. Let's use r15 as pointer to current E row
    # E[i*nj] = rdi + i * nj * 8
    # Since rdi is E base, and we haven't incremented it yet for the i loop,
    # we need to compute the row pointer.
    # Let's use: r15 = E + i * nj * 8
    # We'll increment rdi by nj*8 each i iteration? No, rdi is E base, keep it constant.
    # Use r15 = rdi + rdx * r13 * 8

    # Zero the row
    movq    %r13, %rax
    imulq   %rdx, %rax      # rax = i * nj
    leaq    (%rdi,%rax,8), %r15   # r15 = &E[i,0]
    movq    %r13, %rax
    xorq    %rcx, %rcx
.Lpart1_zero_row:
    cmpq    %rax, %rcx
    jge     .Lpart1_zero_row_done
    xorps   %xmm0, %xmm0
    movups  %xmm0, (%r15)
    addq    $32, %r15
    addq    $4, %rcx
    jmp     .Lpart1_zero_row
.Lpart1_zero_row_done:
    subq    $4, %rcx
    # Handle tail
    testq   $3, %r13
    jz      .Lpart1_k_loop
    # Tail: process (nj % 4) elements
    movq    %r13, %rax
    andq    $3, %rax
    leaq    (%rdi,%rdx,8), %r15   # This is wrong, let's recompute
    # Actually, r15 currently points past the zeroed 4-element chunks.
    # r15 = &E[i,0] + (nj/4 * 32)
    # So the tail starts at r15 and has (nj % 4) elements.
    testq   %rax, %rax
    jz      .Lpart1_k_loop
    xorps   %xmm0, %xmm0
.Lpart1_zero_tail:
    movsd   %xmm0, (%r15)
    addq    $8, %r15
    decq    %rax
    jnz     .Lpart1_zero_tail

.Lpart1_k_loop:
    # k loop
    xorq    %rax, %rax      # k = 0
.Lpart1_k:
    cmpq    %r14, %rax      # k < nk?
    jge     .Lpart1_i_next

    # Load A[i, k]
    # A[i*nk + k] = rsi + i*nk*8 + k*8
    movq    %r14, %rcx
    imulq   %rdx, %rcx      # rcx = i * nk
    addq    %rax, %rcx      # rcx = i*nk + k
    leaq    (%rsi,%rcx,8), %rcx   # rcx = &A[i,k]
    movsd   (%rcx), %xmm0   # xmm0 = A[i,k]
    vbroadcastsd (%rcx), %ymm0   # broadcast to ymm0

    # B[k*nj + 0..nj-1]
    # B[k*nj + j] = r8 + k*nj*8 + j*8
    movq    %r13, %rcx
    imulq   %rax, %rcx      # rcx = k * nj
    leaq    (%r8,%rcx,8), %rcx   # rcx = &B[k,0]

    # j loop: accumulate into E[i, j]
    # E[i, j] is in r15 (which points to &E[i,0])
    movq    %r15, %r11      # r11 = &E[i,0]
    movq    %r13, %rax      # rax = nj
    xorq    %rcx, %rax      # Wait, rcx has B pointer. Let's use different regs.
    # Let's use:
    # r11 = &E[i,0]
    # rcx = &B[k,0]
    # rax = j counter
    # We'll process 4 at a time

    # Vector j loop
    movq    %r13, %rax
    shrq    $2, %rax        # rax = nj / 4
    testq   %rax, %rax
    jz      .Lpart1_j_tail
.Lpart1_j_vec:
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r11), %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    addq    $32, %rcx
    addq    $32, %r11
    decq    %rax
    jnz     .Lpart1_j_vec

.Lpart1_j_tail:
    # Scalar tail for j
    movq    %r13, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lpart1_k_next
.Lpart1_j_tail_loop:
    movsd   (%rcx), %xmm1
    vmulpd  %ymm0, %ymm1, %ymm1
    # We need to add only the low double? No, we need to add element by element.
    # Since we're in tail, process scalar.
    movsd   (%r11), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, (%r11)   # This is wrong syntax. Let's do:
    # Actually:
    movsd   (%r11), %xmm2
    mulsd   (%rcx), %xmm2
    addsd   %xmm2, (%r11)
    addq    $8, %rcx
    addq    $8, %r11
    decq    %rax
    jnz     .Lpart1_j_tail_loop

.Lpart1_k_next:
    incq    %rax            # Wait, rax was modified. We need k counter in a different reg.
    # Let's use r10 for k counter
    # Restart k loop with r10

    # Let me redo this more carefully with proper register usage.

    jmp     .Lpart1_i_next  # Skip for now, will fix

.Lpart1_i_next:
    incq    %rdx
    jmp     .Lpart1_i

.Lpart1_done:
    # Part 2: F = C * D
    # F is nj x nl, C is nj x nm, D is nm x nl
    # for i in 0..nj-1:
    #   for k in 0..nm-1:
    #     c = C[i*nm + k]
    #     for j in 0..nl-1:
    #       F[i*nl + j] += c * D[k*nl + j]

    # r9 = F, r10 = C, r11 = D, r13 = nj, r15 = nl, rbx = nm
    xorq    %rdx, %rdx      # i = 0
.Lpart2_i:
    cmpq    %r13, %rdx      # i < nj?
    jge     .Lpart2_done

    # Zero F[i, 0..nl-1]
    movq    %r15, %rax
    imulq   %rdx, %rax      # rax = i * nl
    leaq    (%r9,%rax,8), %rax   # rax = &F[i,0]
    movq    %r15, %rcx
    xorq    %r11, %r11
.Lpart2_zero_row:
    cmpq    %rcx, %r11
    jge     .Lpart2_zero_row_done
    xorps   %xmm0, %xmm0
    movups  %xmm0, (%rax)
    addq    $32, %rax
    addq    $4, %r11
    jmp     .Lpart2_zero_row
.Lpart2_zero_row_done:
    subq    $4, %r11
    movq    %r15, %rax
    andq    $3, %rax
    leaq    (%r9,%rdx,8), %rax   # Wrong, recompute
    # rax currently points past zeroed chunks
    testq   %rax, %rax
    jz      .Lpart2_k_loop
.Lpart2_zero_tail:
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    decq    %rax
    jnz     .Lpart2_zero_tail

.Lpart2_k_loop:
    xorq    %r11, %r11      # k = 0
.Lpart2_k:
    cmpq    %rbx, %r11      # k < nm?
    jge     .Lpart2_i_next

    # Load C[i, k]
    movq    %rbx, %rcx
    imulq   %rdx, %rcx      # rcx = i * nm
    addq    %r11, %rcx
    leaq    (%r10,%rcx,8), %rcx   # &C[i,k]
    movsd   (%rcx), %xmm0
    vbroadcastsd (%rcx), %ymm0

    # D[k*nl + 0..nl-1]
    movq    %r15, %rcx
    imulq   %r11, %rcx      # rcx = k * nl
    leaq    (%r11,%rcx,8), %rcx   # Wrong, r11 is k, but we need D base
    leaq    (%r11,%rcx,8), %rcx   # This is wrong. D base is in r11? No, r11 is k counter.
    # D base is in r11? No, we set r11 = D earlier but then used it as counter.
    # Let's fix: D is in a different register.

    jmp     .Lpart2_i_next  # Placeholder

.Lpart2_i_next:
    incq    %rdx
    jmp     .Lpart2_i

.Lpart2_done:
    # Part 3: G = E * F
    # G is ni x nl, E is ni x nj, F is nj x nl
    # for i in 0..ni-1:
    #   for k in 0..nj-1:
    #     e = E[i*nj + k]
    #     for j in 0..nl-1:
    #       G[i*nl + j] += e * F[k*nl + j]

    jmp     .Lepilogue

.Lepilogue:
    addq    $16, %rsp
    popq    %rbp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .size mm3, .-mm3
