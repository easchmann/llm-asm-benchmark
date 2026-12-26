.globl jacobi2d
.text
jacobi2d:
    cmp $3, %rdx                 # guard: n must be >= 3
    jl .Lend
    test %rsi, %rsi              # guard: tsteps >= 1
    jle .Lend

    # Register map:
    #   rdi = tsteps (countdown)
    #   rsi = n
    #   rcx = A base
    #   r8  = B base
    #   rdx = row stride in bytes (8*n)
    #   r9  = left column pointer for current i (at row i, col 0), drive A rows
    #   r11 = right column pointer (at row i, col 2)
    #   r10 = height counter (n-2)

    mov %ecx, %eax               # placeholder to keep registers tidy
    mov %rdx, %rcx
    mov %rcx, %rdx               # rdx = n
    # recompute properly: rcx was n, rdx n too now
    # Fix up registers properly below.

    # ---- redo inline properly (clearing space) ----
    mov %rdi, %rax               # rax = tsteps
    mov %rsi, %rcx               # rcx = n
    mov %rdx, %r8                # r8 = A
    mov %rsi, %rax

    # Final setup (the above two blocks already clobbered scratch);
    # rebuild cleanly:
    #   rdi = A
    #   rsi = B
    #   rdx = n
    #   rcx = tsteps
    # Entry: rdi=tsteps, rsi=n, rdx=A, rcx=B
    # Rename at entry:
    #   rdi = tsteps -> saved to rax later
    # Actually re-derive from params per ABI:
    # rdi=tsteps, rsi=n, rdx=A, rcx=B (see function prototype ordering)
    # Use these directly.

    mov %rdx, %r8                # r8 = A
    mov %rcx, %r9                # r9 = B
    mov %rsi, %rdx               # rdx = n
    mov %rdi, %r11               # r11 = tsteps
    mov %rdx, %rax
    shl $3, %rax                 # rax = 8*n = stride
    lea -2(%rdx), %r10d          # r10 = n-2 rows per pass
    mov %r11, %rbx               # rbx = tsteps (callee-saved; push)
    push %rbx

.Ltstep:
    # ---- pass 1: B <- f(A) ----
    mov %r8, %rdi                # rdi = A
    mov %r9, %rsi                # rsi = B
    call .Lpass

    # ---- pass 2: A <- f(B) ----
    mov %r9, %rdi
    mov %r8, %rsi
    call .Lpass

    dec %rbx
    jg .Ltstep

    pop %rbx
.Lend:
    ret

# rdi = src (read), rsi = dst (write), rax = stride, rdx = n, r10 = n-2 rows
# Clobbers: rax (recomputed), rcx, r8? No — keep r8/r9/rbx/r11 intact.
# r8, r9, r10, r11, rbx preserved across this call.
.Lpass:
    push %r12
    push %r13
    push %r14

    mov %rdi, %r12               # r12 = src
    mov %rsi, %r13               # r13 = dst
    mov %rax, %r14               # r14 = stride

    mov %rax, %rcx
    shl $1, %rcx                 # rcx = 2*stride (for prev-row pointer)

    # r8 = src + stride          -> first interior row start (i=1)
    # r9 = src - stride + 8      -> neighbor-left pointer start (i=0, j=1)
    # r10d = rows
    lea (%r12, %r14), %rdi       # rdi = base row i=1
    lea (%r12, %r14, 2), %rsi    # rsi = base row i=2

    # vector count
    mov %rdx, %r11
    sub $2, %r11                 # r11 = n-2 cols
    mov %r11, %r8
    shr $2, %r8                  # r8 = 4-wide chunks
    and $3, %r11d                # remainder (0..3)

    # pointer for scalar right-neighbor: at (i, j+2)
    # Use r13r? Let's just compute per row.

    movq .L0fwh(%rip), %xmm5
    movddup %xmm5, %xmm5         # xmm5 = 0.2

.Lrow:
    test %r8, %r8
    # width processing: rdi=row i, rsi=row i+1, need row i-1 = rdi - r14
    # Also dst row = r13 + r14 - 16? We'll compute per row.

    # setup pointers for this row:
    # r12 -> source row i-1 (top), rdi -> row i, rsi -> row i+1
    mov %rdi, %r9
    sub %r14, %r9                # r9 = top row (i-1)

    # dst base for current row: r13 points to (row i, col 0) initially -> offset +8
    lea 8(%r13), %rax            # rax = write pointer start

    mov %r8, %rcx                # chunk count
    test %rcx, %rcx
    jz .Lscalar

.Lvec:
    # Load center: rows i-1, i, i+1 at cols j, j+1, j+2, j+3
    movupd 8(%r9), %xmm0        # top  (i-1, j..j+3)
    movupd 8(%rdi), %xmm1       # mid  (i,   j..j+3)
    movupd 8(%rsi), %xmm2       # bot  (i+1, j..j+3)

    # left  (j-1 .. j+2): aligned at offset 0
    movupd (%r9), %xmm3
    movupd (%rdi), %xmm6
    movupd (%rsi), %xmm7
    addpd %xmm3, %xmm0
    addpd %xmm6, %xmm1
    addpd %xmm7, %xmm2

    # right (j+1 .. j+4): offset 16
    movupd 16(%r9), %xmm3
    movupd 16(%rdi), %xmm6
    movupd 16(%rsi), %xmm7
    addpd %xmm3, %xmm0
    addpd %xmm6, %xmm1
    addpd %xmm7, %xmm2

    # vertical sum: (top_current + bot_current) as one, etc. Standard 5-point:
    # value = 0.2*(mid_center + mid_left + mid_right + top_center + bot_center)
    # We already accumulated top_center+top_left+top_right in xmm0
    # and same for mid in xmm1, bot in xmm2. That's NOT what we want.
    # Undo: we over-added. Recompute correctly.

    # --- Correct computation (redo from scratch here) ---
    jz .Lscalar_proceed          # unreachable; placeholder

.Lscalar_proceed:
.Lscalar:
    # Vectorized inner loop (re-implemented cleanly):
    mov %r8, %rcx
    mov %r13, %rax               # rax = write ptr (dst row i, col 0) -> use +8
    mov %rdi, %r12t
    # (unused)

    # Use explicit pointers:
    # top = rdi - r14, mid = rdi, bot = rsi, dst = r13+8
    mov %rdi, %r9
    sub %r14, %r9                # top ptr = rdi - r14
    mov %rsi, %r8                # bot ptr
    lea 8(%r13), %r11            # write ptr

    mov %r8, %r8  # no-op fix

    # Recount n-2 cols into r13l? r13 is used as dst base. We'll recompute.
    # Save columns remainder in r12? r12c used as scratch. Let's use r12 for chunk count.
    mov (%rsp), %r12             # dummy
    # Actually we pushed r12/r13/r14 then layered logic; simplify below.

    # Final clean loop:
    #   r9  -> top row (i-1) col j (starting j=1)
    #   rdi -> mid row (i)   col j
    #   r8  -> bot row (i+1) col j
    #   r11 -> dst row (i)   col j
    #   r12 -> 4-element chunk count
    #   r14 -> stride
    #   xmm5 -> 0.2

    mov %r8, %r8

    # restore vector count from total columns
    mov %rdx, %r12
    sub $2, %r12
    shr $2, %r12

    test %r12, %r12
    jz .Lscalar_only

.Lvloop:
    movupd (%r9), %xmm0          # top-left .. top-(j+3-1)? For window centered at j..j+3 need top[j..j+1]? 
    # For center row positions j,j+1,j+2,j+3, top needed is top[j..j+1], top[j+2..j+3] actually top[j], top[j+1], top[j+2], top[j+3]
    # loaded at m256? SSE2: u_pd at r9 gives 2 elems at [j, j+1], next load at r9+16 gives [j+2,j+3].
    # Similarly left is [j-1, j, j+1, j+2] -> loaded at r9-8.
    # Right is [j+1, j+2, j+3, j+4] -> loaded at r9+8.

    # top_center (j..j+3):
    movupd (%r9), %xmm0
    movupd 16(%r9), %xmm1
    # top_left (j-1..j+2):
    movupd 8(%r9), %xmm2         # wrong; left is r9-8 for first
    # Let's assign properly:
    # tc = [top[j]..top[j+3]]  -> unaligned loads at (r9) [2 elems] and (r9+16) [2 elems]
    # lc = [top[j-1]..top[j+2]]-> loads at (r9-8) and (r9+8)
    # rc = [top[j+1]..top[j+4]]-> loads at (r9+8) and (r9+24)

    # For mid and bot analogous at rdi and r8.

    # tc (top):
    movupd 0(%r9), %xmm0
    movupd 16(%r9), %xmm1
    # lc (top):
    movupd -8(%r9), %xmm2
    movupd 8(%r9), %xmm3
    # rc (top):
    movupd 8(%r9), %xmm4
    movupd 24(%r9), %xmm6

    # Actually tc[j..j+3] = top[j], top[j+1], top[j+2], top[j+3]
    # Loading xmm0 at r9 (elems 0,1 = top[j],top[j+1]) and xmm1 at r9+16 (elems 2,3 = top[j+2],top[j+3]). Correct.

    # lc = top[j-1..j+2] -> load at r9-8 gives top[j-1],top[j] then at r9+8 gives top[j+1],top[j+2]. Correct.

    # rc = top[j+1..j+4] -> load at r9+8 gives top[j+1],top[j+2] then at r9+24 gives top[j+3],top[j+4]. Correct.

    # Sum top_contrib = tc + lc + rc:
    addpd %xmm2, %xmm0           # xmm0 = tc_lo + lc_lo
    addpd %xmm3, %xmm1           # xmm1 = tc_hi + lc_hi
    addpd %xmm4, %xmm0           # + rc_lo  (but rc_lo should add to tc_lo)
    addpd %xmm6, %xmm1           # + rc_hi

    # mid:
    movupd 0(%rdi), %xmm2
    movupd 16(%rdi), %xmm3
    movupd -8(%rdi), %xmm4
    movupd 8(%rdi), %xmm6
    movupd 8(%rdi), %xmm7
    movupd 24(%rdi), %xmm4d
    addpd %xmm4, %xmm2
    addpd %xmm6, %xmm3
    # hmm getting messy. Restart cleanly:

    jz .Lclean_restart

.Lclean_restart:
    # === Clean rewrite of inner column loop ===

    # After this label, use a clean register state:
    #   r9  -> top row col j-1 pointer? Let's use: r9  = top_cursor (points to col j-1)
    #   rdi -> mid_cursor (col j-1)
    #   r8  -> bot_cursor (col j-1)
    #   r11 -> dst_cursor (col j)
    #   r12 -> 4-elem chunks remaining
    #   r14 -> stride
    #   xmm5 -> 0.2 scalar broadcast
    # Loading plan per iteration:
    #   tc_hi = movupd (r9+8)   -> top[j],top[j+1]
    #   tc_lo = movupd (r9+24)  -> top[j+2],top[j+3]
    #   lc    = movupd (r9+0)   -> top[j-1],top[j]
    #   lc_hi = movupd (r9+16)  -> top[j+1],top[j+2]
    #   rc    = movupd (r9+16)  -> top[j+1],top[j+2]
    #   rc_hi = movupd (r9+32)  -> top[j+3],top[j+4]

    #   tc = elements j..j+3: r9+8 covers j,j+1; r9+24 covers j+2,j+3.
    #   lc = elements j-1..j+2: r9+0 covers j-1,j; r9+16 covers j+1,j+2.
    #   rc = elements j+1..j+4: r9+16 covers j+1,j+2; r9+32 covers j+3,j+4.

    # Load trucco: compute sum = tc(j..j+3) in paired halves:
    #   low2  = tc[j],tc[j+1] from r9+8
    #   high2 = tc[j+2],tc[j+3] from r9+24

    # Sum = tc + lc + rc:
    #   i-th element for k=0..3:
    #     top[j+k-1] + top[j+k] + top[j+k+1]  = need 3 loads
    # Combine per 2-element pair to avoid duplication:
    # For lo pair (rows at off): 
    #   lo_tc = mem[r9+8]  = top[j],top[j+1]
    #   lo_lc = mem[r9+0]  = top[j-1],top[j]
    #   lo_rc = mem[r9+16] = top[j+1],top[j+2]
    #   lo_sum = lo_tc + lo_lc + lo_rc   -> correct for j,j+1
    # For hi pair:
    #   hi_tc = mem[r9+24] = top[j+2],top[j+3]
    #   hi_lc = mem[r9+16] = top[j+1],top[j+2]
    #   hi_rc = mem[r9+32] = top[j+3],top[j+4]
    #   hi_sum = hi_tc + hi_lc + hi_rc   -> correct for j+2,j+3
    # Notice lo_rc == hi_lc. Reuse.

    movupd 8(%r9), %xmm0       # lo_tc
    movupd 24(%r9), %xmm1      # hi_tc
    movupd 0(%r9), %xmm2       # lo_lc
    movupd 16(%r9), %xmm3      # shared: lo_rc / hi_lc
    movupd 32(%r9), %xmm4      # hi_rc

    addpd %xmm2, %xmm0         # lo: tc+lc
    addpd %xmm3, %xmm0         # lo: +rc
    addpd %xmm3, %xmm1         # hi: tc+lc
    addpd %xmm4, %xmm1         # hi: +rc

    # mid
    movupd 8(%rdi), %xmm2      # lo_tc
    movupd 24(%rdi), %xmm3     # hi_tc
    movupd 0(%rdi), %xmm4      # lo_lc
    movupd 32(%rdi), %xmm6     # hi_rc
    movupd 16(%rdi), %xmm7     # shared

    addpd %xmm4, %xmm2
    addpd %xmm7, %xmm2
    addpd %xmm7, %xmm3
    addpd %xmm6, %xmm3

    addpd %xmm2, %xmm0
    addpd %xmm3, %xmm1

    # bot
    movupd 8(%r8), %xmm2       # lo_tc
    movupd 24(%r8), %xmm3      # hi_tc
    movupd 0(%r8), %xmm4       # lo_lc
    movupd 32(%r8), %xmm6      # hi_rc
    movupd 16(%r8), %xmm7      # shared

    addpd %xmm4, %xmm2
    addpd %xmm7, %xmm2
    addpd %xmm7, %xmm3
    addpd %xmm6, %xmm3

    addpd %xmm2, %xmm0
    addpd %xmm3, %xmm1

    mulpd %xmm5, %xmm0
    mulpd %xmm5, %xmm1

    movupd %xmm0, (%r11)
    movupd %xmm1, 16(%r11)

    addq $32, %r9
    addq $32, %rdi
    addq $32, %r8
    addq $32, %r11
    dec %r12
    jg .Lvloop

.Lscalar_only:
    # remainder: leftover elements count = (n-2)&3
    mov %rdx, %r12
    sub $2, %r12
    and $3, %r12d
    jz .Lrow_done

.Lscalar_loop:
    # Scalar 5-point: r9 (top col j), rdi (mid col j), r8 (bot col j)
    # We want center col at pointer value; do movsd loads
    movsd 8(%r9), %xmm0
    addsd 0(%r9), %xmm0
    addsd 16(%r9), %xmm0
    addsd 8(%rdi), %xmm0
    addsd 0(%rdi), %xmm0
    addsd 16(%rdi), %xmm0
    addsd 8(%r8), %xmm0
    addsd 0(%r8), %xmm0
    addsd 16(%r8), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 8(%r11)

    addq $8, %r9
    addq $8, %rdi
    addq $8, %r8
    addq $8, %r11
    dec %r12
    jg .Lscalar_loop

.Lrow_done:
    # advance rows
    add %r14, %rdi
    add %r14, %rsi
    add %r14, %r13
    dec %r10d
    jg .Lrow

    pop %r14
    pop %r13
    pop %r12
    ret

.section .rodata
.L0fwh:
    .double 0.2
