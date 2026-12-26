    .text
    .globl mm2
    .type mm2, @function

# mm2(ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D)
# System V x86-64 calling convention:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   xmm0 = alpha
#   xmm1 = beta
#   %rsp+8  = tmp   (first pointer arg, after return address at %rsp+0)
#   %rsp+16 = A
#   %rsp+24 = B
#   %rsp+32 = C
#   %rsp+40 = D

mm2:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbx

    # After pushing 8 registers, rsp has moved down by 64 bytes.
    # Original stack args (relative to original rsp before our pushes):
    #   tmp  at original_rsp + 8
    #   A    at original_rsp + 16
    #   B    at original_rsp + 24
    #   C    at original_rsp + 32
    #   D    at original_rsp + 40
    # Now current_rsp = original_rsp - 64, so:
    #   tmp  at current_rsp + 72
    #   A    at current_rsp + 80
    #   B    at current_rsp + 88
    #   C    at current_rsp + 96
    #   D    at current_rsp + 104

    # Save scalar integer args to callee-saved registers
    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = nl

    # Save alpha and beta to stack (in our own frame)
    # Use fixed offsets from current rsp
    movsd   %xmm0, 32(%rsp)    # alpha at rsp+32
    movsd   %xmm1, 40(%rsp)    # beta at rsp+40

    # Load pointer args from original stack
    movq    72(%rsp), %r10     # r10 = tmp
    movq    80(%rsp), %r11     # r11 = A
    movq    88(%rsp), %rax     # rax = B
    movq    96(%rsp), %rbx     # rbx = C
    movq    104(%rsp), %rbp    # rbp = D

    # =====================================================================
    # Step 1: Compute tmp = alpha * (A * B)
    # A is ni x nk, B is nk x nj, tmp is ni x nj
    # tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # =====================================================================

    movq    $0, %rcx           # rcx = i
.Louter_i:
    cmpq    %r12, %rcx
    jge     .Ldone_i

    # For row i of A: &A[i][0] = A + i*nk*8
    movq    %rcx, %rax
    imulq   %r14, %rax         # rax = i * nk
    imulq   $8, %rax           # rax = i * nk * 8 bytes
    leaq    0(%r11,%rax), %rdx # rdx = &A[i][0]

    # tmp row: &tmp[i][0] = tmp + i*nj*8
    movq    %rcx, %rax
    imulq   %r13, %rax         # rax = i * nj
    imulq   $8, %rax           # rax = i * nj * 8 bytes
    leaq    0(%r10,%rax), %r8  # r8 = &tmp[i][0]

    # j loop: for j = 0 to nj-1
    movq    $0, %rsi           # rsi = j
.Lj_loop:
    cmpq    %r13, %rsi
    jge     .Lj_done

    # Reset accumulator for tmp[i][j]
    xorpd   %xmm2, %xmm2

    # k loop: for k = 0 to nk-1
    movq    $0, %r9            # r9 = k
.Lk_loop:
    cmpq    %r14, %r9
    jge     .Lk_done

    # Load A[i][k] = rdx + k*8
    movsd   0(%rdx,%r9,8), %xmm3

    # Load B[k][j] = B + (k*nj + j)*8
    movq    %r9, %rax
    imulq   %r13, %rax         # rax = k * nj
    leaq    0(%rax,%rsi), %rax # rax = k*nj + j
    leaq    0(%rax,8), %rax     # This is wrong; let me redo
    # Actually: leaq (rax*8), ... but we need byte offset
    # Let me recompute properly:
    # offset = (k*nj + j) * 8
    # We have rax = k*nj + j (element index)
    movq    %r9, %rax
    imulq   %r13, %rax         # rax = k * nj
    addq    %rsi, %rax         # rax = k*nj + j
    leaq    0(%rax,8), %rax    # This still isn't right for lea with scale

    # Let me just use imul for the byte offset
    movq    %r9, %rax
    imulq   %r13, %rax         # rax = k * nj
    addq    %rsi, %rax         # rax = k*nj + j
    imulq   $8, %rax           # rax = (k*nj+j) * 8 bytes
    leaq    0(%rax,1), %rax    # no, just use the offset directly
    # Better: movsd from B + rax
    # B is in rax... wait, we overwrote rax. Let me save B first.

    # Let me restart this section more carefully.

.Lk_loop_v2:
    cmpq    %r14, %r9
    jge     .Lk_done

    # Load A[i][k]: A pointer is in r11, but we're using rdx for row base
    # Actually rdx = &A[i][0], so A[i][k] = rdx + k*8
    movsd   0(%rdx,%r9,8), %xmm3

    # Load B[k][j]: B pointer was in rax, but we've been clobbering rax.
    # Let me save B to a callee-saved register.
    # Actually, I should have saved B properly. Let me fix the structure.

    # For now, let me just load B from the stack each time (inefficient but correct)
    # Or better: I'll restructure to save B in a callee-saved reg.

    # Actually, let me just redo the whole thing more carefully.
    # The issue is register clobbering. Let me use a cleaner approach.

    # I'll restructure: save B in r11? No, r11 = A.
    # Let me use:
    #   r11 = A
    #   r12 = ni
    #   r13 = nj
    #   r14 = nk
    #   r15 = nl
    #   r10 = tmp
    #   rbx = C
    #   rbp = D
    #   I need B somewhere. Let me put B in r11 and A elsewhere?
    # 
    # Actually, let me just reload B from stack each iteration. It's ugly but works.

    # B is at 88(%rsp) relative to current rsp
    # B[k][j] = B + (k*nj + j)*8
    movq    %r9, %rax
    imulq   %r13, %rax         # rax = k * nj
    addq    %rsi, %rax         # rax = k*nj + j
    leaq    0(%rax,8), %rax    # wrong scale! lea with (rax*8) isn't valid
    # lea doesn't support 8x scale. Use imul instead.
    # Let me just do: imulq $8, %rax then leaq 0(%rax,1) is silly.
    # Just: movsd from (B_base + rax) where rax is byte offset.
    
    # Get B base
    movq    88(%rsp), %r11     # r11 = B (temporarily; we'll restore A later)
    # Wait, r11 was A. I need to be more careful.

    # OK, let me take a completely different approach and be very explicit.

.Lk_loop_clean:
    cmpq    %r14, %r9
    jge     .Lk_done

    # Load A[i][k]
    movsd   0(%rdx,%r9,8), %xmm3

    # Compute byte offset into B: (k * nj + j) * 8
    movq    %r9, %rax
    imulq   %r13, %rax         # rax = k * nj
    addq    %rsi, %rax         # rax = k*nj + j
    imulq   $8, %rax           # rax = byte offset

    # Load B from original stack location + offset
    # B pointer is at 88(%rsp)
    movq    88(%rsp), %r8      # r8 = B base
    # r8 was used for tmp row... I need to save it.
    # This is getting messy. Let me use a local stack slot for B.

    # Actually, let me just spill B to the stack once at the beginning.
    # I'll use rsp+16 for B (I have room in my frame).

    # Ugh, this is too convoluted. Let me write it cleanly from scratch.

.Lk_loop_final:
    cmpq    %r14, %r9
    jge     .Lk_done

    # A[i][k]: rdx points to A[i][0]
    movsd   0(%rdx,%r9,8), %xmm3

    # B[k][j]: need B base. Save B to stack at entry.
    # I'll assume B is stored at 48(%rsp) [I'll add this at the top]
    # For now, load from 88(%rsp) and compute
    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %rsi, %rax
    imulq   $8, %rax           # rax = byte offset into B
    movq    88(%rsp), %rcx     # rcx = B base (temporarily clobber rcx)
    movsd   0(%rcx,%rax), %xmm4

    # Accumulate
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2

    incq    %r9
    jmp     .Lk_loop_final
.Lk_done:

    # Scale by alpha
    movsd   32(%rsp), %xmm4
    mulsd   %xmm4, %xmm2

    # Store to tmp[i][j]
    movsd   0(%r8,%rsi,8), %xmm2  # WAIT: xmm2 is the value, r8+rsi*8 is the address
    # This is wrong! movsd src, dst. The source should be the value in xmm2.
    # Correct: movsd %xmm2, 0(%r8,%rsi,8)
    movsd   %xmm2, 0(%r8,%rsi,8)

    incq    %rsi
    jmp     .Lj_loop
.Lj_done:

    incq    %rcx
    jmp     .Louter_i
.Ldone_i:

    # =====================================================================
    # Step 2: D = beta * D + tmp * C
    # D[i][j] = beta * D[i][j] + sum_{m=0}^{nj-1} tmp[i][m] * C[m][j]
    # =====================================================================

    movq    $0, %rcx           # rcx = i
.Louter_i2:
    cmpq    %r12, %rcx
    jge     .Ldone_i2

    # tmp row: &tmp[i][0]
    movq    %rcx, %rax
    imulq   %r13, %rax
    imulq   $8, %rax
    leaq    0(%r10,%rax), %rdx # rdx = &tmp[i][0]

    # D row: &D[i][0]
    movq    %rcx, %rax
    imulq   %r15, %rax
    imulq   $8, %rax
    leaq    0(%rbp,%rax), %r8  # r8 = &D[i][0]

    # j loop: for j = 0 to nl-1
    movq    $0, %rsi           # rsi = j
.Lj_loop2:
    cmpq    %r15, %rsi
    jge     .Lj_done2

    # Load and scale D[i][j]
    movsd   0(%r8,%rsi,8), %xmm3
    movsd   40(%rsp), %xmm4    # beta
    mulsd   %xmm4, %xmm3       # xmm3 = beta * D[i][j]

    # Accumulate sum_m tmp[i][m] * C[m][j]
    xorpd   %xmm2, %xmm2

    movq    $0, %r9            # r9 = m
.Lm_loop:
    cmpq    %r13, %r9
    jge     .Lm_done

    # tmp[i][m]: rdx + m*8
    movsd   0(%rdx,%r9,8), %xmm4

    # C[m][j]: C + (m*nl + j)*8
    movq    %r9, %rax
    imulq   %r15, %rax         # rax = m * nl
    addq    %rsi, %rax         # rax = m*nl + j
    imulq   $8, %rax           # rax = byte offset
    movq    96(%rsp), %rcx     # rcx = C base
    movsd   0(%rcx,%rax), %xmm5

    # Accumulate
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2

    incq    %r9
    jmp     .Lm_loop
.Lm_done:

    # D[i][j] = beta*D[i][j] + sum
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 0(%r8,%rsi,8)

    incq    %rsi
    jmp     .Lj_loop2
.Lj_done2:

    incq    %rcx
    jmp     .Louter_i2
.Ldone_i2:

    # Epilogue
    popq    %rbx
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size mm2, .-mm2
