    .text
    .globl gesummv
gesummv:
    # rdi = n
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y
    # xmm0 = alpha
    # xmm1 = beta

    # Save input pointers (caller-saved, so we may use r10-r11)
    mov    %rsi, %r10          # A row pointer (will advance)
    mov    %rdx, %r11          # B row pointer (will advance)
    mov    %rdi, %r12          # n (caller-saved? r12 is callee-saved! use r13 instead)
    # Actually r10-r11 are caller-saved; we can use them freely.
    # We need n for loop bounds; keep in r13 (caller-saved? r13 is callee-saved)
    # Let's use rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11 are caller-saved.
    # r12-r15 are callee-saved, so avoid them.

    mov    %rdi, %r13          # n (use r13? r13 is callee-saved, so avoid)
    # Use rdx? We need B pointer. Let's use:
    # r10 = A pointer, r11 = B pointer, r12 = n (but r12 is callee-saved)
    # Better: use rsi for A, rdx for B, rcx for tmp, r8 for x, r9 for y.
    # We'll keep n in rdi (caller-saved) but we need to use rdi as loop bound.
    # So: rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y.
    # For row loop, use r10 as i, r11 as j counter.
    # For vector counter, use rax.
    # We must not clobber rsi, rdx, rcx, r8, r9 because we need them each iteration.
    # We'll copy them to caller-saved temps: rsi->rax? No, use r10 and r11 as row pointers.
    # Let's do:
    # r10 = A pointer (original), r11 = B pointer (original), but we need n in rdi.

    # So:
    # rdi = n
    # rsi = A (will be used as A row pointer? but rsi must be preserved? No, caller-saved)
    # rdx = B (caller-saved)
    # rcx = tmp
    # r8  = x
    # r9  = y
    # We'll use r10 = A_row, r11 = B_row, but we need n in a register.
    # Use r13? No, callee-saved. Use rdi and decrement? No, need n in loop.
    # Use r12? callee-saved. So we'll have to save rdi somewhere.
    # Since rdi, rsi, rdx, rcx, r8, r9 are all caller-saved, we can use them freely.
    # But we need to keep the original pointers for next rows. So we can update rsi and rdx in place.
    # Let's do:
    # r10 = i (row index), r11 = j (column index)
    # rsi = A_row (advance), rdx = B_row (advance)
    # n stays in rdi.

    xor    %r10, %r10          # i = 0

.Lrow_loop:
    cmp    %rdi, %r10
    jge    .Lend

    # Clear accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # tmp_sum
    vxorpd %ymm3, %ymm3, %ymm3   # y_sum

    # Vector loop counter: rax = n & ~3
    mov    %rdi, %rax
    and    $-4, %rax

    # Use rsi as A_row, rdx as B_row (they already point to current row)
    # Use r11 as j
    xor    %r11, %r11            # j = 0

.Lvector_loop:
    cmp    %rax, %r11
    jge    .Lvector_done

    # Load x[j..j+3]
    vmovupd (%r8, %r11, 8), %ymm4

    # tmp += A_row[j..j+3] * x
    vmovupd (%rsi, %r11, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # y += B_row[j..j+3] * x
    vmovupd (%rdx, %r11, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    add    $4, %r11
    jmp    .Lvector_loop

.Lvector_done:
    # Reduce ymm2 (tmp) and ymm3 (y) to scalars
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vmovddup %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vmovddup %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    # Scalar tail: for j from rax to n-1
.Lscalar_loop:
    cmp    %rdi, %r11
    jge    .Lscalar_done

    # Load x[j]
    movsd  (%r8, %r11, 8), %xmm4

    # tmp += A_row[j] * x[j]
    movsd  (%rsi, %r11, 8), %xmm5
    mulsd  %xmm4, %xmm5
    addsd  %xmm5, %xmm2

    # y += B_row[j] * x[j]
    movsd  (%rdx, %r11, 8), %xmm5
    mulsd  %xmm4, %xmm5
    addsd  %xmm5, %xmm3

    inc    %r11
    jmp    .Lscalar_loop

.Lscalar_done:
    # Store tmp[i]
    movsd  %xmm2, (%rcx, %r10, 8)

    # Compute y[i] = alpha * tmp_sum + beta * y_sum
    # Use xmm4 as temp for alpha * tmp_sum
    movapd %xmm0, %xmm4
    mulsd  %xmm2, %xmm4
    mulsd  %xmm1, %xmm3
    addsd  %xmm4, %xmm3
    movsd  %xmm3, (%r9, %r10, 8)

    # Advance row pointers by n*8 bytes
    mov    %rdi, %rax
    shl    $3, %rax            # n * 8
    add    %rax, %rsi
    add    %rax, %rdx

    inc    %r10
    jmp    .Lrow_loop

.Lend:
    vzeroupper
    ret
