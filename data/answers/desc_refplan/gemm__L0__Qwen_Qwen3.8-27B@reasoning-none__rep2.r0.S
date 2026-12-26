# x86-64 GNU as, AT&T syntax
# System V calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
#   xmm0 = alpha, xmm1 = beta
# All matrices are double, row-major.

    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # rbx = nj & ~3 (end of vector part, number of columns in multiples of 4)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r12 = ni (outer row loop counter)
    movq    %rdi, %r12
    # r13 = nj (for column loop bounds)
    movq    %rsi, %r13
    # r14 = nk (for k loop bound)
    movq    %rdx, %r14

    # rcx = C (current row pointer)
    # r8  = A (current row pointer)
    # r9  = B (base pointer)
    # xmm0 = alpha, xmm1 = beta

    # Broadcast beta to ymm
    movapd  %xmm1, %xmm2
    movhlps %xmm2, %xmm3   # now xmm3 has high half... actually let's do it properly
    # Better: use vbroadcastsd
    vbroadcastsd %xmm1, %ymm5   # ymm5 = beta in all 4 lanes

.row_loop:
    testq   %r12, %r12
    jle     .done

    # --- Scale C[i,*] by beta ---
    # Vector part: j from 0 to rbx-1 step 4
    movq    %rbx, %rax          # rax = column index j
    leaq    (%rcx), %rdi        # pointer to C[i]
.scale_vec:
    testq   %rax, %rax
    jge     .scale_scalar
    vloadu128 (%rdi), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vstorp128 %ymm3, (%rdi)
    addq    $4, %rax
    addq    $32, %rdi
    jmp     .scale_vec
.scale_scalar:
    # rax is now >= rbx, continue scalar
    # We need to handle from max(rbx, 0) to nj
    # Actually let's restructure: do vector up to rbx, then scalar from rbx to nj
    # Let me redo this more carefully

    # Actually, let me restructure the approach.
    # Let me restart the inner loop structure more carefully.

    # I'll use a cleaner structure below. Let me rewrite.

    # For each row i (r12 counts down from ni):
    #   1) Scale C row by beta
    #   2) For each k (0 to nk-1):
    #        s = alpha * A[i][k]
    #        broadcast s to ymm
    #        For each j (0 to nj-1):
    #            C[i][j] += s * B[k][j]
    #   3) Advance row pointers

    # Let me just write it out properly with explicit loops.

    # Scale C[i,*] by beta
    # Vector part
    movq    %rbx, %rax
    movq    %rcx, %rdi
.scale_v:
    testq   %rax, %rax
    jle     .scale_s
    vmovupd (%rdi), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    addq    $32, %rdi
    addq    $4, %rax
    jmp     .scale_v
.scale_s:
    # Scalar part: from rax to r13 (nj)
    # Wait, rax should be rbx here if we went through vector loop.
    # But if rbx == 0, rax == 0.
    testq   %rax, %rax
    jle     .scale_s_done
    # But if rbx < nj, we need to start scalar at rbx
    # The vector loop stopped when rax <= 0, meaning rax went below 0.
    # Actually the loop condition is: while rax > 0 (since we add 4 each time,
    # and rbx is multiple of 4, rax will hit 0 exactly).
    # So after vector loop, if rbx > 0, rax == 0.
    # If rbx == 0, rax == 0.
    # So we always need scalar from max(0, rbx) to nj.
    # But if rbx == nj, no scalar needed.
    # Let me just: scalar from rbx to nj.
    movq    %rbx, %rax
.scale_s2:
    cmpq    %r13, %rax
    jge     .scale_done
    vmulsd  %xmm1, (%rdi, %rax, 8), %xmm3
    vmovsd  %xmm3, (%rdi, %rax, 8)
    addq    $1, %rax
    jmp     .scale_s2
.scale_done:

    # --- Inner k loop ---
    movq    $0, %r11            # k = 0
    movq    %r9, %r10           # r10 = pointer to B[k] row (starts at B)
.k_loop:
    cmpq    %r14, %r11
    jge     .row_advance
    # s = alpha * A[i][k]
    # A[i][k] is at r8 + 8*k
    # r8 points to start of A's current row
    movq    %r11, %rax
    # r8 + 8*r11
    # Compute address
    movq    %r8, %rdi
    imulq   $8, %rax, %rax
    addq    %rax, %rdi
    vmulsd  %xmm0, (%rdi), %xmm3
    # Broadcast xmm3 to ymm3
    vbroadcastsd %xmm3, %ymm3

    # For each j: C[i][j] += ymm3 * B[k][j]
    # r10 points to B[k][0]
    # Vector part
    movq    %rbx, %rax
    movq    %rcx, %rdi          # C[i] row
.k_v:
    testq   %rax, %rax
    jle     .k_s
    vmovupd (%rdi), %ymm4
    vmovupd (%r10), %ymm2
    vfmadd231pd %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%rdi)
    addq    $32, %rdi
    addq    $32, %r10
    addq    $4, %rax
    jmp     .k_v
.k_s:
    # Scalar part
    movq    %rbx, %rax
    # Need C[i] base again
    movq    %rcx, %rdi
.k_s2:
    cmpq    %r13, %rax
    jge     .k_next
    # C[i][j] += s * B[k][j]
    # xmm3 has s
    # B[k][j] at r10 + 8*(rax - rbx)?? No, r10 was advanced during vector loop.
    # We need B[k] base again. r9 is B base. B[k] = r9 + 8*nj*k
    # Let me compute: B[k] = r9 + 8*r13*r11
    # But we can just use: we know r10 after vector loop points to B[k] + 8*rbx
    # Actually simpler: recompute B[k] base
    # B[k][j] for scalar j >= rbx: address = r9 + 8*r13*r11 + 8*rax
    # C[i][j]: address = rcx + 8*rax
    # Let's use registers
    # rax = j (from rbx to nj-1)
    # C address: rcx + 8*rax
    # B address: r9 + 8*r13*r11 + 8*rax
    movq    %r13, %rbx2         # save nj... hmm, rbx is callee saved and we're using it
    # Actually I should have saved nj somewhere else. Let me use r13 which has nj.
    # B[k][j] = r9 + 8 * (r13 * r11 + rax)
    # Let me compute offset = 8 * (r13 * r11 + rax)
    # = 8*r13*r11 + 8*rax
    # 
    # C[i][j] = rcx + 8*rax
    # B[k][j] = r9 + 8*r13*r11 + 8*rax
    # 
    # Let me compute:
    # offset_B = 8*(r13*r11 + rax)
    # But we can also note: B[k][j] = (r9 + 8*r13*r11) + 8*rax
    # Let me precompute B_row_k = r9 + 8*r13*r11 once per k iteration.

    # Hmm, this is getting complicated. Let me restructure.
    # I'll compute B_row_base = r9 + 8*r13*r11 at the start of each k iteration.

    # Actually, let me just reload. The overhead is acceptable for correctness first.
    # 
    # C[i][j]:
    vmulsd  (%rcx, %rax, 8), %xmm2, %xmm2   # C[i][j] (temporarily)
    # B[k][j] = r9 + 8*r13*r11 + 8*rax
    # Let me compute:
    movq    %r13, %rdi
    imulq   %r11, %rdi           # r13 * r11
    addq    %rax, %rdi           # r13*r11 + rax
    imulq   $8, %rdi, %rdi       # * 8
    addq    %r9, %rdi            # B[k][j] address
    vmulsd  (%rdi), %xmm2, %xmm2 # C[i][j] * B[k][j]
    vaddsd  %xmm3, %xmm2, %xmm2  # + s
    vmovsd  %xmm2, (%rcx, %rax, 8)
    addq    $1, %rax
    jmp     .k_s2
.k_next:
    # Advance k
    addq    $1, %r11
    jmp     .k_loop

.row_advance:
    # Advance to next row
    # rcx += 8*nj
    # r8 += 8*nk
    # r12--
    movq    %r13, %rax
    imulq   $8, %rax, %rax
    addq    %rax, %rcx
    movq    %r14, %rax
    imulq   $8, %rax, %rax
    addq    %rax, %r8
    decq    %r12
    jmp     .row_loop

.done:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
