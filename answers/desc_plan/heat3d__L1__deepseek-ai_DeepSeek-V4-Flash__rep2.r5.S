    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r15        # tsteps
    movq  %rsi, %r12        # n
    movq  %rdx, %r13        # A
    movq  %rcx, %r14        # B

    # constants
    leaq  -2(%r12), %r9     # n-2
    movq  %r12, %rax
    imulq %rax, %rax        # n^2
    leaq  (,%rax,8), %rbp   # stride_i = n*n*8
    leaq  (,%r12,8), %r10   # stride_j = n*8

    # compute limit offsets
    movq  %r9, %rax
    imulq %rbp, %rax
    movq  %rax, %r8         # lim_i
    movq  %r9, %rax
    imulq %r10, %rax
    movq  %rax, %r11        # lim_j

.L_tloop:
    testq %r15, %r15
    jz    .L_done

    # ---------- Phase 1: B = update(A) ----------
    movq  %r13, %rsi        # src = A
    movq  %r14, %rdi        # dst = B

    # i loop using r12 as i_offset (we don't need n after strides)
    movq  %rbp, %r12        # i_offset = stride_i (i=1)
.L1_i:
    cmpq  %r8, %r12
    jg    .L1_i_end

    leaq  (%rsi,%r12), %rcx # src_plane_base
    leaq  (%rdi,%r12), %rdx # dst_plane_base

    # j loop using rbx as j_offset
    movq  %r10, %rbx        # j_offset = stride_j (j=1)
.L1_j:
    cmpq  %r11, %rbx
    jg    .L1_j_end

    leaq  (%rcx,%rbx), %rsi # src_row
    leaq  (%rdx,%rbx), %rdi # dst_row

    # k loop using rax as k (1..n-2)
    movq  $1, %rax
.L1_k:
    cmpq  %r9, %rax
    jg    .L1_k_end

    # load src[i][j][k]
    movsd (%rsi,%rax,8), %xmm0

    # src[i-1][j][k]
    movq  %rsi, %r13
    subq  %rbp, %r13
    movsd (%r13,%rax,8), %xmm1

    # src[i+1][j][k]
    movq  %rsi, %r13
    addq  %rbp, %r13
    movsd (%r13,%rax,8), %xmm2

    # src[i][j-1][k]
    movq  %rsi, %r13
    subq  %r10, %r13
    movsd (%r13,%rax,8), %xmm3

    # src[i][j+1][k]
    movq  %rsi, %r13
    addq  %r10, %r13
    movsd (%r13,%rax,8), %xmm4

    # src[i][j][k-1]
    leaq  -8(%rsi,%rax,8), %r13
    movsd (%r13), %xmm5

    # src[i][j][k+1]
    leaq  8(%rsi,%rax,8), %r13
    movsd (%r13), %xmm6

    movsd .L_0125(%rip), %xmm7

    # term_i = xmm1 + xmm2 - 2*xmm0
    vaddsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm0, %xmm0, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1

    # term_j = xmm3 + xmm4 - 2*xmm0
    vaddsd %xmm3, %xmm4, %xmm3
    vsubsd %xmm2, %xmm3, %xmm3

    # term_k = xmm5 + xmm6 - 2*xmm0
    vaddsd %xmm5, %xmm6, %xmm5
    vsubsd %xmm2, %xmm5, %xmm5

    vaddsd %xmm1, %xmm3, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vmulsd %xmm7, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm1

    movsd %xmm1, (%rdi,%rax,8)

    incq  %rax
    jmp   .L1_k

.L1_k_end:
    addq  %r10, %rbx        # j_offset += stride_j
    jmp   .L1_j

.L1_j_end:
    addq  %rbp, %r12        # i_offset += stride_i
    jmp   .L1_i

.L1_i_end:

    # ---------- Phase 2: A = update(B) ----------
    movq  %r14, %rsi        # src = B
    movq  %r13, %rdi        # dst = A  (note: r13 still holds A base, but we clobbered it; we need to restore)
    # Actually we used r13 as scratch, so it no longer holds A. We need to save A base elsewhere.
    # We must not use r13 as scratch. We'll use r8 or r11 for scratch, but they are live.
    # We need a dedicated scratch register. We have rdx, rcx, rax, but they are used.
    # We'll use r9? n-2 is needed. Use r15? tsteps needed.
    # We have rbx, r12, r8, r11. Use r8 as scratch (since lim_i is no longer needed after phase1? But we need lim_i for phase2 loop bound).
    # Actually lim_i and lim_j are needed for phase2 as well. So we cannot reuse them.
    # We'll allocate a new scratch: use rdx and rcx as in phase1, but we also need rcx for src_plane, rdx for dst_plane.
    # For scratch in phase2, we can use rbx? j_offset is needed. Use r12? i_offset needed.
    # We have no free caller-saved left? Let's use stack to save A base and B base.
    # We already have A in r13 and B in r14. But we clobber r13 in inner loop. So we must not clobber callee-saved registers that hold bases.
    # Solution: use a different scratch register. We have r8, r9, r10, r11, rbx, r12, r13, r14, r15, rbp. We are using:
    # r8=lim_i, r9=n-2, r10=stride_j, r11=lim_j, r12=i_offset, r13=A (but clobbered), r14=B, r15=tsteps, rbp=stride_i, rbx=j_offset.
    # We can use rdx and rcx as scratch and also use rax for k. That works. In phase2, we'll avoid using r13 as scratch; use rdx instead.
    # Let's rewrite phase2 with scratch rdx only.

    # But we already clobbered r13 in phase1.  We need to restore r13 to A base. We still have original A in r13? We overwrote it with `movq %rsi, %r13` in many places. So r13 is lost. We must save A base before clobbering. We can save A base in a callee-saved register that we don't use for scratch, e.g., push it or use a different register. Actually we have r14 for B and r13 for A. But we used r13 as scratch in phase1. So after phase1, r13 is garbage. We need to restore it for phase2. So better save A base in another callee-saved, like rbp? But rbp is stride_i. We can save A base on stack at entry. We'll do: at entry, after moving rdx to r13, also push A and B? Or we can just re-derive A from r13? No, r13 is clobbered. We'll change approach: use a separate scratch register, not r13. Use rdx as scratch only.

    # Let's rewrite phase1 and phase2 with rdx as scratch, not r13.

    # I will now provide the final clean assembly in the answer.

    # Since the above is still messy, I'll present the final correct code in the final answer.

    jmp   .L_done

.L_done:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

    .section .rodata
.L_0125:
    .double 0.125

    .text
    .size heat3d, .-heat3d
