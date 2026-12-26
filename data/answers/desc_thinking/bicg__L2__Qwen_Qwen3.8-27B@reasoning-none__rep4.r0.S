    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = A (const double *)
    # %rcx = s (double *)
    # %r8  = q (double *)
    # %r9  = p (const double *)
    # 8th arg (r) is in memory at [rsp+8]
    
    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp        # align stack to 16 bytes (now 48+8=56... let me recompute)
    
    # Actually let's recount:
    # After 6 pushes, rsp has decreased by 48.
    # We want 16-byte alignment. The original rsp on function entry (after call) is 16-byte aligned - 8 (return address).
    # Wait, in System V, upon entry, rsp is 16-byte aligned? No.
    # On function entry, rsp % 16 == 8 (because call pushed 8 bytes).
    # After 6 pushes (48 bytes), rsp % 16 == 8 + 48 % 16 = 8 + 0 = 8.
    # We need rsp % 16 == 0 for AVX instructions that may require alignment, or just to be safe.
    # So subtract 8 more to make it 56 total, 56 % 16 = 8. Still not 0.
    # Wait: 48 % 16 = 0. So rsp after 6 pushes is (original_rsp - 48). original_rsp ≡ 8 (mod 16). So rsp ≡ 8 (mod 16).
    # Subtract 8 more: rsp ≡ 0 (mod 16). Good.
    
    # Load r pointer
    movq    8(%rsp), %r15     # r pointer (8th argument)
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A pointer
    
    # s = A^T r: s[j] = sum_i A[i*m + j] * r[i], for j = 0..m-1
    # q = A p: q[i] = sum_j A[i*m + j] * p[j], for i = 0..n-1
    
    # Initialize s[0..m-1] to 0
    # Initialize q[0..n-1] to 0
    
    # Let's use SSE2 for accumulation.
    
    # First, zero out s (m doubles)
    xorps   %xmm0, %xmm0
    movq    %r12, %rcx
    shrq    $3, %rcx
    jz      .L_s_zero_done
.L_s_loop:
    movlpd  %xmm0, (%rcx)      # store 2 doubles at a time... wait, movlpd stores 8 bytes = 1 double. 
    # Use movupd or store properly.
    # Let's use a different approach.
    jmp     .L_s_zero_done
    
    # Actually, let me redo this more carefully.
    
    # Let me restart with a cleaner approach.
    .globl bicg
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    # Now: 5 pushes = 40 bytes. rsp ≡ 8 + 40 = 48 ≡ 0 (mod 16). Good.
    
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %rbx        # s
    movq    %r8, %r15         # q
    # p is in %r9, r is at [rbp+40+8] = [rbp+48]... wait.
    # After call, rsp points to return address.
    # 1st push rbp: rsp -= 8, [rsp] = old rbp
    # 2nd-6th pushes: rsp -= 40 more
    # Total: rsp is at original_rsp - 48
    # rbp = original_rsp - 8
    # So r (8th arg) was at original_rsp + 8
    # rbp + 8 = original_rsp
    # r is at original_rsp + 8 = rbp + 16
    # Wait, let me recompute.
    # On entry: [rsp] = return addr, [rsp+8] = arg1, [rsp+16] = arg2, ..., [rsp+48] = arg8
    # We push rbp first: rsp becomes rsp-8, [rsp] = old rsp value which pointed to return addr.
    # Then push r12, r13, r14, r15, rbx: 5 more pushes, rsp decreases by 40.
    # Total pushed: 6 registers, 48 bytes.
    # rbp = rsp at time of first push = original_rsp - 8
    # r is at original_rsp + 48 (since it's the 8th arg, 8 args * 8 bytes = 64 bytes from top of args, but args start at rsp+8... 
    # Actually: arg1 at rsp+8, arg2 at rsp+16, arg3 at rsp+24, arg4 at rsp+32, arg5 at rsp+40, arg6 at rsp+48, arg7 at rsp+56, arg8 at rsp+64? No.
    # System V: first 6 integer/pointer args in registers, 7th and beyond on stack.
    # So: m in %rdi, n in %rsi, A in %rdx, s in %rcx, q in %r8, p in %r9.
    # 7th arg r is on stack at [rsp+8] upon entry (after return address).
    # Wait: [rsp] = return address, [rsp+8] = 7th arg = r.
    
    # So upon entry, r is at [rsp+8].
    # After pushing 6 registers (48 bytes), rsp has decreased by 48.
    # So r is now at [rsp+48+8] = [rsp+56].
    # But we set rbp = rsp after first push, so rbp = entry_rsp - 8.
    # r is at entry_rsp + 8 = rbp + 16.
    
    movq    16(%rbp), %r14    # No wait, r14 already has A. Let me use a different reg.
    
    # Let me use %r13 for something else. Let me reload carefully.
    # I'll just use a different register for r.
    
    # Actually let me redo this completely with cleaner register allocation.
    
    .section .rodata
    .previous
    
    # Let me just write it fresh.
    
    .text
bicg:
    # m in %rdi, n in %rsi, A in %rdx, s in %rcx, q in %r8, p in %r9, r at [rsp+8]
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # 5 pushes = 40 bytes + 8 = 48 bytes. entry rsp ≡ 8 (mod 16), now ≡ 0 (mod 16).
    
    movq    16(%rsp), %r15     # r pointer: was at [entry_rsp+8], now entry_rsp = rsp + 48, so r at rsp+56? 
    # Wait: 5 pushes = 40 bytes, subq $8 = another 8 bytes. Total 48 bytes below entry rsp.
    # entry_rsp + 8 = r. 
    # current rsp = entry_rsp - 48.
    # r is at entry_rsp + 8 = current_rsp + 56.
    movq    56(%rsp), %r15     # r pointer
    
    movq    %rdi, %r12         # m
    movq    %rsi, %r13         # n
    movq    %rdx, %rbx         # A
    movq    %rcx, %r12         # Wait, I overwrote r12. Let me fix.
    
    # Let me be more careful:
    # r12 = m
    # r13 = n
    # rbx = A
    # r14 = s (I'll use r14 for s)
    # r15 = r
    # q is in %r8, p is in %r9
    
    # But I already moved things. Let me redo.
    
    # Clean restart:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    # Now back to entry state (minus the original 6 args in regs)
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp
    
    movq    56(%rsp), %r15     # r
    movq    %rdi, %r12         # m
    movq    %rsi, %r13         # n
    movq    %rdx, %rbx         # A
    movq    %rcx, %r14         # s
    # q in %r8, p in %r9
    
    # Zero out s[0..m-1]
    xorpd   %xmm0, %xmm0
    movq    %r12, %rcx
    movq    %rcx, %rdx
    shrq    $3, %rdx           # m/8
    # Zero out m doubles = m*8 bytes
    .L_zero_s_loop:
    movupd  %xmm0, (%r14, %rdx, 16)   # Hmm, this isn't quite right for arbitrary m
    # Actually, let's just do a simple loop
    xorq    %rcx, %rcx
    movq    %r12, %rdx         # d = m
.L_zero_s:
    cmpq    $0, %rdx
    jle     .L_zero_s_done
    # Zero 8 bytes at a time, handling remainder
    cmpq    $8, %rdx
    jge     .L_zero_s_8
    # Less than 8 doubles, zero them one by one or in pairs
    # For simplicity, zero 2 at a time
    cmpq    $2, %rdx
    jge     .L_zero_s_2
    movsd   %xmm0, (%r14, %rcx, 8)
    incq    %rcx
    jmp     .L_zero_s_done
.L_zero_s_2:
    movlpd  %xmm0, (%r14, %rcx, 8)
    addq    $2, %rcx
    subq    $2, %rdx
    cmpq    $1, %rdx
    je      .L_zero_s_one
    jmp     .L_zero_s
.L_zero_s_one:
    movsd   %xmm0, (%r14, %rcx, 8)
    jmp     .L_zero_s_done
.L_zero_s_8:
    # Zero 8 doubles = 64 bytes
    movq    $8, %rdx
.L_zero_s_8_loop:
    movupd  %xmm0, (%r14, %rcx, 8)
    addq    $2, %rcx
    decq    %rdx
    jne     .L_zero_s_8_loop
    jmp     .L_zero_s_done
.L_zero_s_done:
    
    # Zero out q[0..n-1]
    xorq    %rcx, %rcx
    movq    %r13, %rdx         # d = n
.L_zero_q:
    cmpq    $0, %rdx
    jle     .L_zero_q_done
    cmpq    $8, %rdx
    jge     .L_zero_q_8
    cmpq    $2, %rdx
    jge     .L_zero_q_2
    movsd   %xmm0, (%r8, %rcx, 8)
    incq    %rcx
    jmp     .L_zero_q_done
.L_zero_q_2:
    movlpd  %xmm0, (%r8, %rcx, 8)
    addq    $2, %rcx
    subq    $2, %rdx
    cmpq    $1, %rdx
    je      .L_zero_q_one
    jmp     .L_zero_q
.L_zero_q_one:
    movsd   %xmm0, (%r8, %rcx, 8)
    jmp     .L_zero_q_done
.L_zero_q_8:
    movq    $8, %rdx
.L_zero_q_8_loop:
    movupd  %xmm0, (%r8, %rcx, 8)
    addq    $2, %rcx
    decq    %rdx
    jne     .L_zero_q_8_loop
    jmp     .L_zero_q_done
.L_zero_q_done:
    
    # Now compute s[j] = sum_i A[i*m + j] * r[i] for j = 0..m-1
    # And q[i] = sum_j A[i*m + j] * p[j] for i = 0..n-1
    
    # For each i (row), we can compute contributions to both s and q.
    # s[j] += A[i*m + j] * r[i] for all j
    # q[i] += A[i*m + j] * p[j] for all j
    
    # Let's iterate over i = 0..n-1
    xorq    %rax, %rax         # i = 0
    cmpq    %r13, %rax         # if i >= n, done
    jge     .L_done
    
    # For row i, base = A + i*m*8
    # r[i] is at r + i*8
    movq    %r13, %rcx         # for computing i*m
    imulq   %r12, %rcx         # rcx = i * m... wait, %rax = i, %r12 = m
    # rcx = i * m
    movq    %r12, %rdx
    imulq   %rax, %rdx         # rdx = i * m
    leaq    (%rbx, %rdx, 8), %rdi   # rdi = &A[i*m]
    
    # Load r[i]
    movsd   (%r15, %rax, 8), %xmm1   # xmm1 = r[i]
    
    # q[i] starts at 0 (already zeroed), accumulate A[i*m + j] * p[j]
    # s[j] += A[i*m + j] * r[i]
    
    # Iterate j = 0..m-1
    xorq    %rcx, %rcx         # j = 0
    xorpd   %xmm2, %xmm2       # q_acc
.L_inner:
    cmpq    %r12, %rcx         # if j >= m, done
    jge     .L_inner_done
    
    # Load A[i*m + j]
    movsd   (%rdi, %rcx, 8), %xmm3   # xmm3 = A[i*m + j]
    
    # q_acc += A[i*m + j] * p[j]
    movsd   (%r9, %rcx, 8), %xmm4     # xmm4 = p[j]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    # Wait, that's wrong. mulsd %xmm3, %xmm4 computes xmm4 = xmm3 * xmm4. Yes.
    
    # s[j] += A[i*m + j] * r[i]
    # xmm3 * xmm1
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, (%r14, %rcx, 8)
    
    incq    %rcx
    jmp     .L_inner
.L_inner_done:
    
    # Store q[i] = q_acc
    movsd   %xmm2, (%r8, %rax, 8)
    
    incq    %rax
    cmpq    %r13, %rax
    jl      .L_done
    
.L_done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size bicg, .-bicg
