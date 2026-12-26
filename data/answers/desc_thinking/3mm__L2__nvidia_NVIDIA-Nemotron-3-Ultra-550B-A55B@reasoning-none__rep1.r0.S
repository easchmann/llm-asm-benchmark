.globl mm3
.type mm3,@function
mm3:
    # System V AMD64 ABI register usage:
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl
    # R8  = nm, R9  = E
    # Stack: [rsp+0] = return addr, [rsp+8] = A, [rsp+16] = B, [rsp+24] = F, [rsp+32] = C, [rsp+40] = D, [rsp+48] = G

    # Save non-volatile registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments
    movq    56(%rsp), %r10    # A
    movq    64(%rsp), %r11    # B
    movq    72(%rsp), %r12    # F
    movq    80(%rsp), %r13    # C
    movq    88(%rsp), %r14    # D
    movq    96(%rsp), %r15    # G

    # R9 = E, R8 = nm
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl

    # ============================================================
    # Step 1: Compute E = A * B  (ni x nk) * (nk x nj) -> (ni x nj)
    # ============================================================
    testq   %rdi, %rdi        # ni == 0?
    je      .L_step2
    testq   %rsi, %rsi        # nj == 0?
    je      .L_step2
    testq   %rdx, %rdx        # nk == 0?
    je      .L_step2

    movq    %rdi, %rbx        # rbx = ni (outer loop counter)
    xorq    %rbp, %rbp        # rbp = i = 0

.L_i_loop:
    # i = rbp
    movq    %rsi, %r10        # r10 = nj
    xorq    %r11, %r11        # r11 = j = 0

.L_j_loop:
    # j = r11
    # Initialize accumulator to 0
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    %rdx, %r12        # r12 = nk
    xorq    %r13, %r13        # r13 = k = 0

    # Pointers: A[i*nk + k], B[k*nj + j]
    # A_base = R9 (E) is output, A input is at 56(%rsp) = r10 originally, but we saved in r10? 
    # Let's re-check register allocation.
    # r10 = A (from stack), r11 = B, r12 = F, r13 = C, r14 = D, r15 = G.
    # Wait, I used r10 for nj in inner loop. Need to save A, B pointers in non-volatile or stack.
    # r10, r11 are volatile. r12-r15 non-volatile.
    # I saved A in r10, B in r11. Then overwrote r10, r11.
    # Fix: Move A, B to non-volatile or stack slots.
    # r12, r13, r14, r15 used for F, C, D, G.
    # rbx = ni, rbp = i, r10 = nj (inner), r11 = j, r12 = nk (inner), r13 = k.
    # No free non-volatile regs for A, B pointers.
    # Use stack slots or spill.

    # Let's restart register allocation cleanly.

    # Non-volatile: rbx, rbp, r12, r13, r14, r15
    # Volatile: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11

    # Args:
    # ni (rdi), nj (rsi), nk (rdx), nl (rcx), nm (r8)
    # E (r9), A (stack), B (stack), F (stack), C (stack), D (stack), G (stack)

    # Save pointers to non-volatile / stack
    # r12 = A, r13 = B, r14 = F, r15 = G
    # rbp = i, rbx = ni
    # rsi = nj, rcx = nl, r8 = nm, rdx = nk
    # r9 = E
    # rdi = ni (copy to rbx)
    # Need C, D pointers. Stack slots.

    # Prologue:
    # push rbx, rbp, r12, r13, r14, r15
    # mov 56(%rsp), r12  # A
    # mov 64(%rsp), r13  # B
    # mov 72(%rsp), r14  # F
    # mov 80(%rsp), %rax # C -> save to stack or r15? r15=G.
    # mov 88(%rsp), %rax # D
    # mov 96(%rsp), r15  # G

    # Let's use stack slots for C, D to save registers.
    # r12=A, r13=B, r14=F, r15=G.
    # C_ptr at -8(%rbp), D_ptr at -16(%rbp) after frame setup? Or just relative to rsp.
    # After 6 pushes, rsp aligned? 6*8=48. rsp%16=8. Aligned for SSE? Yes, 16-byte aligned if rsp%16==8 before call? 
    # Entry rsp%16=8. Push 6 regs -> 48 bytes. rsp%16=8. Good.

    # Re-write from top with correct allocation.

    # --- Restart Implementation ---

.globl mm3
.type mm3,@function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Stack: 0:rbx, 8:rbp, 16:r12, 24:r13, 32:r14, 40:r15
    # Args on stack start at 48(%rsp) = return addr? No.
    # Call pushes return addr. 
    # rsp on entry: ret_addr
    # push rbx -> rsp+8
    # push rbp -> rsp+16
    # push r12 -> rsp+24
    # push r13 -> rsp+32
    # push r14 -> rsp+40
    # push r15 -> rsp+48
    # Args: 56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G

    movq    56(%rsp), %r12    # r12 = A
    movq    64(%rsp), %r13    # r13 = B
    movq    72(%rsp), %r14    # r14 = F
    movq    80(%rsp), %rax
    movq    %rax, 48(%rsp)    # Save C to stack slot (overwrites old r15 slot? No, 48 is r15 save slot. Wait.)
    # Stack layout after pushes:
    # 0(%rsp)  : rbx
    # 8(%rsp)  : rbp
    # 16(%rsp) : r12
    # 24(%rsp) : r13
    # 32(%rsp) : r14
    # 40(%rsp) : r15
    # 48(%rsp) : return address
    # 56(%rsp) : A
    # 64(%rsp) : B
    # 72(%rsp) : F
    # 80(%rsp) : C
    # 88(%rsp) : D
    # 96(%rsp) : G
    # So 48(%rsp) is return address. Cannot overwrite.
    # Use 104(%rsp), 112(%rsp) for C, D. Or callee-saved space below rsp? 
    # sub $16, %rsp to make space.
    subq    $16, %rsp         # Align stack? 48+16=64, 16-byte aligned.
    movq    80(%rsp), %rax    # C (was 80, now 96)
    movq    %rax, 0(%rsp)     # Save C at [rsp]
    movq    88(%rsp), %rax    # D (was 88, now 104)
    movq    %rax, 8(%rsp)     # Save D at [rsp+8]
    # Now G is at 96(%rsp) -> 112(%rsp)
    movq    112(%rsp), %r15   # r15 = G

    # Registers now:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # r12 = A, r13 = B, r14 = F, r15 = G
    # [rsp] = C, [rsp+8] = D
    # rbx, rbp free for loops.

    # ============================================================
    # Step 1: E = A * B  (ni x nk) * (nk x nj) -> (ni x nj)
    # ============================================================
    movq    %rdi, %rbx        # rbx = ni
    testq   %rbx, %rbx
    je      .L_step2
    testq   %rsi, %rsi        # nj
    je      .L_step2
    testq   %rdx, %rdx        # nk
    je      .L_step2

    xorq    %rbp, %rbp        # rbp = i = 0

.L_i_loop:
    movq    %rsi, %r10        # r10 = nj
    xorq    %r11, %r11        # r11 = j = 0

.L_j_loop:
    # Compute E[i*nj + j] = sum_k A[i*nk+k] * B[k*nj+j]
    # Pointers:
    # A_row = r12 + i*nk*8
    # B_col = r13 + j*8 (stride nj*8)
    # Accumulators: xmm0, xmm1, xmm2, xmm3 (4-way unroll)
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    %rdx, %r12        # r12 = nk (clobber A ptr! r12 holds A)
    # PROBLEM: r12 holds A pointer. Need nk in another reg.
    # rdx holds nk initially. Save nk to non-volatile? rbx=ni, rbp=i.
    # r13=B, r14=F, r15=G.
    # No free non-volatile.
    # Keep nk in rdx? But rdx is volatile, might be clobbered by function calls (none), but safe.
    # However, inner loop needs nk counter. Use rcx? rcx=nl.
    # Use r8? r8=nm.
    # Use r9? r9=E.
    # Use r10? r10=nj.
    # Use r11? r11=j.
    # Use rax? free.
    # Use rdx for nk counter. But outer loops need nk? Only inner loop.
    # So use rdx as k counter. But need nk limit.
    # mov %rdx, %rax; use rax as limit, rdx as counter? Or vice versa.
    # Let's use rax for k counter, rdx holds nk limit.

    # Re-organize inner loop registers:
    # r12 = A (base)
    # r13 = B (base)
    # r9  = E (base)
    # rbp = i
    # r11 = j
    # rsi = nj
    # rdx = nk
    # rax = k
    # r10 = tmp
    # rcx, r8, r14, r15, rbx preserved.

    movq    %rdx, %r10        # r10 = nk (limit)
    xorq    %rax, %rax        # rax = k = 0

    # Precompute A_row_base = r12 + rbp * rdx * 8
    # Precompute B_col_base = r13 + r11 * 8
    # Precompute E_idx = r9 + (rbp * rsi + r11) * 8

    # Use lea for address calculation in loop.
    # A_ptr = r12 + rax*8 (since row-major, A[i*nk + k] = A_row + k*8)
    # B_ptr = r13 + rax * rsi * 8 + r11*8 = (r13 + r11*8) + rax * (rsi*8)
    # Stride for B is nj * 8.

    movq    %rsi, %r11        # r11 = nj (stride for B) -- overwrites j!
    # Need j saved. rbp=i, rbx=ni, r10=nk, rax=k, rdx=nk_limit, r12=A, r13=B, r14=F, r15=G, r9=E, r8=nm, rcx=nl.
    # rsi = nj. r11 = j.
    # Conflict: rsi needed for E index (i*nj+j). r11 needed for j.
    # Can compute E offset without rsi? E_offset = (i*nj + j)*8.
    # Keep nj in rsi. Keep j in r11.
    # Need B_stride = nj*8. Compute once per j loop? Or keep in register.
    # Registers tight.
    # Spill j to stack? Or compute B_ptr = B + k*nj*8 + j*8.
    # Let's keep j in r11. Keep nj in rsi.
    # Compute B_stride = rsi * 8 in r10? r10=nk.
    # Use stack for nk limit? Or keep nk in rdx, counter in rax.
    # rdx = nk limit.
    # rax = k.
    # r10 = B_stride (nj*8).
    # r11 = j.
    # r12 = A_base.
    # r13 = B_base.
    # r9 = E_base.
    # rbp = i.
    # rbx = ni.
    # rsi = nj.
    # rcx = nl.
    # r8 = nm.
    # r14 = F.
    # r15 = G.
    # [rsp] = C.
    # [rsp+8] = D.

    # This works if we compute B_stride = nj*8 before k-loop.
    # But r10 used for nk limit. Move nk limit to stack or rdx.
    # rdx is nk limit. rax is k.
    # r10 free for B_stride.
    # r11 = j.
    # r12 = A.
    # r13 = B.
    # r14 = F.
    # r15 = G.
    # r9 = E.
    # rbp = i.
    # rbx = ni.
    # rsi = nj.
    # rcx = nl.
    # r8 = nm.
    # rax = k.
    # rdx = nk.
    # r10 = B_stride.
    # r11 = j.
    # All good.

    # Back to .L_j_loop entry:
    # r11 = j, rsi = nj, rdx = nk, r12 = A, r13 = B, rbp = i, r9 = E.

.L_j_loop:
    movq    %rsi, %r10        # r10 = nj
    salq    $3, %r10          # r10 = nj * 8 (B_stride)
    movq    %r11, %rax        # rax = j (save j)
    # Compute A_row_base = r12 + rbp * rdx * 8
    movq    %rbp, %r11        # r11 = i (tmp)
    imulq   %rdx, %r11        # r11 = i * nk
    salq    $3, %r11          # r11 = i * nk * 8
    addq    %r12, %r11        # r11 = A_row_base
    # Compute B_col_base = r13 + rax * 8 (j*8)
    leaq    (%r13,%rax,8), %r13  # r13 = B_col_base (CLOBBERS B BASE!)
    # Cannot clobber r13 (B base). Need B base for next j.
    # Use r14? r14=F. r15=G.
    # Use stack? Or register.
    # Save B base to stack slot? [rsp+16]?
    # sub $8, %rsp earlier? We have 16 bytes at rsp.
    # Use 16(%rsp) for B_base.
    movq    %r13, 16(%rsp)    # Save B base
    leaq    (%r13,%rax,8), %r13  # r13 = B_col_base
    # Compute E_ptr = r9 + (rbp * rsi + rax) * 8
    movq    %rbp, %rax        # rax = i
    imulq   %rsi, %rax        # rax = i * nj
    addq    %r11, %rax        # Wait, r11 is A_row_base. rax = i*nj + j? r11 holds j? No, rax held j, moved to r11? 
    # Messy. Let's use standard register calling convention style within function.
    # Use rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11 as volatiles.
    # Preserve rbx, rbp, r12, r13, r14, r15.
    # r12=A, r13=B, r14=F, r15=G, rbp=i, rbx=ni.
    # Volatiles: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
    # Loop counters: i (rbp), j (r11), k (rax).
    # Limits: ni (rbx), nj (rsi), nk (rdx), nl (rcx), nm (r8).
    # Pointers: E(r9), A(r12), B(r13), F(r14), C([rsp]), D([rsp+8]), G(r15).
    # Inner loop k:
    #   A_ptr = r12 + (rbp*rdx + rax)*8
    #   B_ptr = r13 + (rax*rsi + r11)*8
    #   Accumulate.
    # This addressing is complex for LEA.
    # Better: Precompute row/col bases.
    # A_row = r12 + rbp * rdx * 8
    # B_col = r13 + r11 * 8
    # B_stride = rsi * 8
    # E_ptr = r9 + (rbp * rsi + r11) * 8

    # Compute A_row:
    movq    %rbp, %rax
    imulq   %rdx, %rax        # rax = i * nk
    leaq    (%r12,%rax,8), %r10  # r10 = A_row (clobbers r10/B_stride)
    # Compute B_col:
    leaq    (%r13,%r11,8), %r11  # r11 = B_col (clobbers j)
    # Compute B_stride:
    leaq    (,%rsi,8), %r8     # r8 = nj*8 (clobbers nm)
    # Compute E_ptr:
    movq    %rbp, %rax
    imulq   %rsi, %rax        # rax = i * nj
    addq    %r11, %rax        # Wait, r11 is now B_col. j lost.
    # Need j saved. 
    # This is getting too register-starved for 3 nested loops with 5 arrays.
    # Standard approach: Spill loop counters/limits to stack. Keep pointers in regs.
    # Use stack frame for locals.

    # Allocate stack space for locals: i, j, k, nk, nj, nl, nm, A, B, C, D, E, F, G, strides.
    # Too much overhead.
    # Alternative: Blocking/Tiling? Problem says sizes runtime, no assumption. Simple loops expected.
    # Accept spilling.

    # Let's define stack frame:
    # rbp = frame pointer.
    # push rbp; mov rsp, rbp.
    # Sub rsp, 128 for locals.
    # But requirement: "Do not call any other function". Leaf function, no frame pointer needed necessarily.
    # But makes life easier.

    # RESTART with Frame Pointer.

.globl mm3
.type mm3,@function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp         # Local storage, 16-byte aligned (64+48=112, 112%16=0? 48%16=0. 64%16=0. Good.)

    # Save args to stack/local regs
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack args: 16(%rbp)=ret, 24(%rbp)=A, 32(%rbp)=B, 40(%rbp)=F, 48(%rbp)=C, 56(%rbp)=D, 64(%rbp)=G
    movq    %rdi, -8(%rbp)    # ni
    movq    %rsi, -16(%rbp)   # nj
    movq    %rdx, -24(%rbp)   # nk
    movq    %rcx, -32(%rbp)   # nl
    movq    %r8,  -40(%rbp)   # nm
    movq    %r9,  -48(%rbp)   # E
    movq    24(%rbp), %rax
    movq    %rax, -56(%rbp)   # A
    movq    32(%rbp), %rax
    movq    %rax, -64(%rbp)   # B
    movq    40(%rbp), %rax
    movq    %rax, -72(%rbp)   # F
    movq    48(%rbp), %rax
    movq    %rax, -80(%rbp)   # C
    movq    56(%rbp), %rax
    movq    %rax, -88(%rbp)   # D
    movq    64(%rbp), %rax
    movq    %rax, -96(%rbp)   # G

    # Now all params in stack slots. Registers free.
    # Use rbx, r12, r13, r14, r15, rbp for loops/pointers.
    # But rbp is frame pointer.
    # Use rbx=i, r12=j, r13=k, r14, r15 for pointers.
    # Actually, keep pointers in registers for inner loop.

    # ============================================================
    # Step 1: E = A * B
    # ============================================================
    movq    -8(%rbp), %rbx    # ni
    testq   %rbx, %rbx
    je      .L_step2
    movq    -16(%rbp), %r12   # nj
    testq   %r12, %r12
    je      .L_step2
    movq    -24(%rbp), %r13   # nk
    testq   %r13, %r13
    je      .L_step2

    movq    -56(%rbp), %r14   # A
    movq    -64(%rbp), %r15   # B
    movq    -48(%rbp), %r9    # E

    xorq    %r10, %r10        # r10 = i = 0
    movq    %rbx, %rbx        # ni limit in rbx

.L_i_loop:
    movq    %r12, %r11        # r11 = nj limit
    xorq    %r8, %r8          # r8 = j = 0

    # Precompute A_row_base = r14 + r10 * nk * 8
    movq    %r10, %rax
    imulq   %r13, %rax        # rax = i * nk
    salq    $3, %rax
    addq    %r14, %rax        # rax = A_row_base
    # Save A_row_base to stack or register? r14 free? r14=A base. r15=B base. r9=E base.
    # Use r14 for A_row_base? But need A base for next i.
    # Save A_row_base in r14, keep A base in stack? Or compute each time.
    # Compute each time in inner loop? No, once per i.
    # Keep A_row_base in r14. Save A base to stack slot -56(%rbp) already done.
    movq    %rax, %r14        # r14 = A_row_base

    # Precompute E_row_base = r9 + r10 * nj * 8
    movq    %r10, %rax
    imulq   %r12, %rax        # rax = i * nj
    salq    $3, %rax
    addq    %r9, %rax         # rax = E_row_base
    movq    %rax, %r9         # r9 = E_row_base (clobbers E base, saved at -48)

.L_j_loop:
    # Compute E[i*nj + j] = sum_k A[i*nk+k] * B[k*nj+j]
    # A_ptr = r14 + k*8
    # B_ptr = r15 + k * (nj*8) + j*8
    # Accumulate.

    # Precompute B_col_base = r15 + r8*8 (j*8)
    leaq    (%r15,%r8,8), %rax    # rax = B_col_base
    # Precompute B_stride = nj*8
    movq    %r12, %rdx
    salq    $3, %rdx              # rdx = nj*8

    # Pointers for vector loop:
    # r14 = A_row_base (base + k*8)
    # rax = B_col_base (base + k*rdx)
    # rdx = B_stride
    # r13 = nk (limit)
    # r10 = i, r8 = j, r11 = nj, rbx = ni, r12 = nj, r9 = E_row_base
    # Accumulators: xmm0, xmm1, xmm2, xmm3

    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    %r13, %rcx        # rcx = nk
    xorq    %r13, %r13        # r13 = k = 0 (reuse r13 for k)
    # r13 was nk, now k. nk limit in rcx.

    # Vectorized loop: 4 doubles per iter (2x vmovupd? or 4x scalar? AVX2: 4 doubles = 256 bits = 4 doubles. ymm holds 4 doubles.
    # Use YMM registers for 4x unroll.
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    # Process 4 doubles at a time (nk multiple of 4)
    # But nk arbitrary. Scalar cleanup.
    # Let's do 2x YMM (8 doubles) or 1x YMM (4 doubles).
    # Use 1 YMM accumulator for simplicity? No, 4 accumulators for ILP.
    # Use 4 YMM accumulators? 4*32=128 bytes registers. Only 16 YMM regs.
    # Use 2 YMM accumulators (ymm0, ymm1) for 8 doubles per iter.
    # Loop unroll 4? 
    # Keep simple: 1 YMM accumulator (4 doubles), unroll 4 -> 16 doubles/iter.
    # Or scalar with 4 accumulators (xmm0..3) as before. SSE2 compatible.
    # Requirement: "You may use SSE2, AVX and AVX2". Use AVX2 YMM for 4x double.
    # Let's use 4 YMM accumulators: ymm0, ymm1, ymm2, ymm3. 16 doubles/iter.
    # Requires nk multiple of 16 for main loop.
    # Too complex for arbitrary size without messy cleanup.
    # Standard: Scalar loop with 4 accumulators (xmm0..3) unrolled 4x. Good for any nk.
    # Or AVX2 4x double (YMM) with 1 accumulator, unroll 4.
    # Let's stick to SSE2 style 4x scalar accumulators (xmm0..3) for simplicity and correctness.
    # It's faster than naive scalar.

    # Revert to xmm0..3 accumulators.
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    # r14 = A_ptr (advances by 8)
    # rax = B_ptr (advances by rdx)
    # rcx = nk limit
    # r13 = k counter

.L_k_loop:
    # Check remaining >= 4
    movq    %rcx, %rdi
    subq    %r13, %rdi
    cmpq    $4, %rdi
    jl      .L_k_cleanup

    # Load 4 doubles from A
    vmovupd (%r14), %xmm4
    vmovupd 16(%r14), %xmm5
    # Load 4 doubles from B (strided)
    # B is not contiguous! B[k*nj + j], B[(k+1)*nj + j] ...
    # Cannot load 4 contiguous doubles from B unless nj=1.
    # Matrix B is row-major: B[k][j]. Next k is next row, stride nj.
    # So B elements for fixed j are STRIDED by nj*8.
    # Cannot vectorize load from B easily without gather (AVX2 has vpgatherdd but for int, vgatherdpd for double? AVX2 has vgatherdpd).
    # vgatherdpd ymm, [base + index*scale]. Indices 0,1,2,3. Scale=8. Base = B_col_base.
    # Indices = k, k+1, k+2, k+3. But k increments by 4.
    # Can use vgatherdpd to load 4 doubles from B.
    # But gather is slow on Haswell/Skylake. Better to transpose B or use scalar.
    # Given "high-performance", but no blocking, gather might be ok? Or scalar.
    # Scalar 4 accumulators is standard for this layout (A row, B col).
    # A is contiguous, B is strided.
    # Load A vector (4 doubles), broadcast B scalars? Or load B scalars.
    # Best: Load 4 A doubles (contiguous). Load 4 B doubles (scalar loads).
    # FMA: acc += a * b.
    # Requires 4 loads for B.
    # Let's do scalar loads for B, vector load for A.
    # But A is contiguous, so vmovupd loads 4 A's.
    # Then multiply by 4 B scalars.
    # vmovupd (%r14), %ymm4  # 4 A's
    # vmovsd (%rax), %xmm5    # B0
    # vmovsd (%rax, %rdx, 1), %xmm6 # B1
    # ...
    # Shuffle/broadcast B to ymm, vmulpd, vaddpd.
    # Overhead high.
    # Simpler: Pure scalar loop with 4 accumulators, unrolled 4.
    # movsd, mulsd, addsd.
    # Modern CPUs: 2 loads, 1 FMA per cycle. 4 accumulators hide latency.
    # Let's write scalar unrolled 4.

    # Scalar Unroll 4:
    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0

    movsd   8(%r14), %xmm4
    leaq    (%rax,%rdx), %rax  # rax += stride (B_ptr for k+1)
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1

    movsd   16(%r14), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2

    movsd   24(%r14), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm3

    addq    $32, %r14         # A_ptr += 32 (4*8)
    leaq    (%rax,%rdx), %rax  # B_ptr += stride (for k+4)
    addq    $4, %r13          # k += 4
    jmp     .L_k_loop

.L_k_cleanup:
    # Handle remaining 1,2,3 elements
    cmpq    %r13, %rcx
    je      .L_k_done
    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %r13
    cmpq    %r13, %rcx
    je      .L_k_done
    addq    $8, %r14
    leaq    (%rax,%rdx), %rax
    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1
    incq    %r13
    cmpq    %r13, %rcx
    je      .L_k_done
    addq    $8, %r14
    leaq    (%rax,%rdx), %rax
    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2
    incq    %r13

.L_k_done:
    # Horizontal sum of xmm0..3
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    # Store to E
    movsd   %xmm0, (%r9,%r8,8)  # E_row_base + j*8

    incq    %r8                 # j++
    cmpq    %r11, %r8           # nj
    jne     .L_j_loop

    incq    %r10                # i++
    cmpq    %rbx, %r10          # ni
    jne     .L_i_loop

    # Restore E base pointer from stack for Step 2? Step 2 uses E as input (A*B).
    # E base is at -48(%rbp).
    movq    -48(%rbp), %r9      # Restore E base

.L_step2:
    # ============================================================
    # Step 2: F = C * D  (nj x nm) * (nm x nl) -> (nj x nl)
    # ============================================================
    # F is at -72(%rbp), C at -80(%rbp), D at -88(%rbp)
    # nj = -16(%rbp), nm = -40(%rbp), nl = -32(%rbp)
    movq    -16(%rbp), %rbx     # nj
    testq   %rbx, %rbx
    je      .L_step3
    movq    -40(%rbp), %r12     # nm
    testq   %r12, %r12
    je      .L_step3
    movq    -32(%rbp), %r13     # nl
    testq   %r13, %r13
    je      .L_step3

    movq    -80(%rbp), %r14     # C
    movq    -88(%rbp), %r15     # D
    movq    -72(%rbp), %r9      # F

    xorq    %r10, %r10          # i = 0 (row of C/F)
    movq    %rbx, %rbx          # nj limit

.L_i_loop2:
    movq    %r13, %r11          # nl limit
    xorq    %r8, %r8            # j = 0 (col of D/F)

    # C_row_base = r14 + r10 * nm * 8
    movq    %r10, %rax
    imulq   %r12, %rax
    salq    $3, %rax
    addq    %r14, %rax
    movq    %rax, %r14          # r14 = C_row_base

    # F_row_base = r9 + r10 * nl * 8
    movq    %r10, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r9, %rax
    movq    %rax, %r9           # r9 = F_row_base

.L_j_loop2:
    # F[i*nl + j] = sum_k C[i*nm+k] * D[k*nl+j]
    # C_ptr = r14 + k*8 (contiguous)
    # D_ptr = r15 + k * (nl*8) + j*8 (strided by nl)
    leaq    (%r15,%r8,8), %rax      # rax = D_col_base
    movq    %r13, %rdx
    salq    $3, %rdx                # rdx = nl*8 (D_stride)

    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    %r12, %rcx        # rcx = nm limit
    xorq    %r12, %r12        # r12 = k = 0

.L_k_loop2:
    movq    %rcx, %rdi
    subq    %r12, %rdi
    cmpq    $4, %rdi
    jl      .L_k_cleanup2

    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0

    movsd   8(%r14), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1

    movsd   16(%r14), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2

    movsd   24(%r14), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm3

    addq    $32, %r14
    leaq    (%rax,%rdx), %rax
    addq    $4, %r12
    jmp     .L_k_loop2

.L_k_cleanup2:
    cmpq    %r12, %rcx
    je      .L_k_done2
    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %r12
    cmpq    %r12, %rcx
    je      .L_k_done2
    addq    $8, %r14
    leaq    (%rax,%rdx), %rax
    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1
    incq    %r12
    cmpq    %r12, %rcx
    je      .L_k_done2
    addq    $8, %r14
    leaq    (%rax,%rdx), %rax
    movsd   (%r14), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2
    incq    %r12

.L_k_done2:
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r9,%r8,8)

    incq    %r8
    cmpq    %r11, %r8
    jne     .L_j_loop2

    incq    %r10
    cmpq    %rbx, %r10
    jne     .L_i_loop2

    # Restore F base? Not needed. Restore C, D bases? Not needed.
    # Step 3 needs E (A*B), F (C*D), G output.
    movq    -48(%rbp), %r10   # E base (A*B)
    movq    -72(%rbp), %r11   # F base (C*D)
    movq    -96(%rbp), %r12   # G base
    movq    -8(%rbp), %rbx    # ni
    movq    -32(%rbp), %r13   # nl
    movq    -16(%rbp), %r14   # nj (common dim)

.L_step3:
    # ============================================================
    # Step 3: G = E * F  (ni x nj) * (nj x nl) -> (ni x nl)
    # ============================================================
    testq   %rbx, %rbx
    je      .L_done
    testq   %r13, %r13
    je      .L_done
    testq   %r14, %r14
    je      .L_done

    xorq    %r15, %r15        # i = 0
    movq    %rbx, %rbx        # ni limit

.L_i_loop3:
    movq    %r13, %r8         # nl limit
    xorq    %r9, %r9          # j = 0

    # E_row_base = r10 + r15 * nj * 8
    movq    %r15, %rax
    imulq   %r14, %rax
    salq    $3, %rax
    addq    %r10, %rax
    movq    %rax, %r10        # r10 = E_row_base

    # G_row_base = r12 + r15 * nl * 8
    movq    %r15, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r12, %rax
    movq    %rax, %r12        # r12 = G_row_base

.L_j_loop3:
    # G[i*nl + j] = sum_k E[i*nj+k] * F[k*nl+j]
    # E_ptr = r10 + k*8 (contiguous)
    # F_ptr = r11 + k * (nl*8) + j*8 (strided)
    leaq    (%r11,%r9,8), %rax      # rax = F_col_base
    movq    %r13, %rdx
    salq    $3, %rdx                # rdx = nl*8 (F_stride)

    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    %r14, %rcx        # rcx = nj limit
    xorq    %r14, %r14        # r14 = k = 0

.L_k_loop3:
    movq    %rcx, %rdi
    subq    %r14, %rdi
    cmpq    $4, %rdi
    jl      .L_k_cleanup3

    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0

    movsd   8(%r10), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1

    movsd   16(%r10), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2

    movsd   24(%r10), %xmm4
    leaq    (%rax,%rdx), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm3

    addq    $32, %r10
    leaq    (%rax,%rdx), %rax
    addq    $4, %r14
    jmp     .L_k_loop3

.L_k_cleanup3:
    cmpq    %r14, %rcx
    je      .L_k_done3
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %r14
    cmpq    %r14, %rcx
    je      .L_k_done3
    addq    $8, %r10
    leaq    (%rax,%rdx), %rax
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm1
    incq    %r14
    cmpq    %r14, %rcx
    je      .L_k_done3
    addq    $8, %r10
    leaq    (%rax,%rdx), %rax
    movsd   (%r10), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2
    incq    %r14

.L_k_done3:
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r12,%r9,8)

    incq    %r9
    cmpq    %r8, %r9
    jne     .L_j_loop3

    incq    %r15
    cmpq    %rbx, %r15
    jne     .L_i_loop3

.L_done:
    # Epilogue
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
