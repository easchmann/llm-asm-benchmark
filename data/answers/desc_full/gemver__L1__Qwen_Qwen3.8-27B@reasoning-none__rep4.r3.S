    .file   "gemver.S"
    .text
    .globl  gemver
    .type   gemver, @function

    # System V AMD64 calling convention:
    # rdi = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rdx = A (double*)
    # rcx = u1 (const double*)
    # r8  = v1 (const double*)
    # r9  = u2 (const double*)
    # [rsp+8]  = v2 (const double*)
    # [rsp+16] = w (double*)
    # [rsp+24] = x (double*)
    # [rsp+32] = y (const double*)
    # [rsp+40] = z (const double*)

gemver:
    push    %rbp
    push    %r15
    push    %r14
    push    %r13
    push    %r12
    push    %rbx
    push    %r11
    push    %r10

    # After 8 pushes (64 bytes), original stack args are at:
    #   [%rsp+64] = v2
    #   [%rsp+72] = w
    #   [%rsp+80] = x
    #   [%rsp+88] = y
    #   [%rsp+96] = z

    # Save space for local variables (alpha, beta) and any temporaries
    sub     $32, %rsp

    # Load saved arguments into registers
    # First, we need to be careful: we've subtracted from rsp, so the offsets change
    # Original stack args were at [rsp+64], etc. Now rsp is 32 lower, so they're at [rsp+96], etc.
    
    # Let's use r10, r11, rbx, r12, r13, r14, r15 for pointers
    # We need: A, u1, v1, u2, v2, w, x, y, z, n
    
    # From the prologue pushes and the sub, let's recompute offsets:
    # After 8 pushes, rsp points to the 8th push (r10)
    # The original arguments:
    #   rdi, xmm0, xmm1, rdx, rcx, r8, r9 were in registers
    #   [original_rsp+8] = v2, [original_rsp+16] = w, [original_rsp+24] = x, [original_rsp+32] = y, [original_rsp+40] = z
    # After 8 pushes, original_rsp = rsp + 64
    # After sub $32, rsp = original_rsp + 64 - 32 = original_rsp + 32
    # So original_rsp = rsp - 32
    # Thus:
    #   v2 at [original_rsp + 8] = [rsp - 32 + 8] = [rsp - 24]
    #   w  at [original_rsp + 16] = [rsp - 32 + 16] = [rsp - 16]
    #   x  at [original_rsp + 24] = [rsp - 32 + 24] = [rsp - 8]
    #   y  at [original_rsp + 32] = [rsp - 32 + 32] = [rsp + 0]
    #   z  at [original_rsp + 40] = [rsp - 32 + 40] = [rsp + 8]
    
    # Wait, let me re-think. Let's just save everything to local stack space to be safe.
    
    # Local stack layout after sub $32, %rsp:
    # [rsp+0]  = n
    # [rsp+8]  = A
    # [rsp+16] = u1
    # [rsp+24] = v1
    # [rsp+32] = u2
    # [rsp+40] = v2
    # [rsp+48] = w
    # [rsp+56] = x
    # [rsp+64] = y
    # [rsp+72] = z
    # [rsp+80] = alpha (double, 8 bytes)
    # [rsp+88] = beta (double, 8 bytes)
    
    # We need 96 bytes of local space. Let's use sub $96, %rsp instead.
    # Let me redo the prologue.
    
    # Actually, let's just use a different approach. Save all needed values to callee-saved registers.
    
    # r12 = n
    # r13 = A
    # r14 = u1
    # r15 = v1
    # rbx = u2
    # r10 = v2
    # r11 = w
    # rbp = x
    # r12 is taken by n, so we need another register for y and z
    # We have limited registers. Let's use the stack for y and z pointers, and alpha/beta.
    
    # Let me restructure:
    # After 8 pushes, rsp is 64 bytes below the original rsp.
    # Original stack args (relative to original rsp):
    #   [0]  = return address (not accessed directly)
    #   [8]  = v2
    #   [16] = w
    #   [24] = x
    #   [32] = y
    #   [40] = z
    # Current rsp = original rsp + 64
    # So relative to current rsp:
    #   v2 at [rsp - 56]
    #   w  at [rsp - 48]
    #   x  at [rsp - 40]
    #   y  at [rsp - 32]
    #   z  at [rsp - 24]
    
    # Let's allocate local space and copy everything there.
    
    # Add more local space
    sub     $64, %rsp   # Total local space: 32 + 64 = 96 bytes below original rsp + 64
    
    # Now let's just load all pointers and scalars into callee-saved registers and local stack.
    
    # Load n
    mov     %rdi, %r12        # r12 = n
    
    # Load A
    mov     %rdx, %r13        # r13 = A
    
    # Load u1
    mov     %rcx, %r14        # r14 = u1
    
    # Load v1
    mov     %r8, %r15         # r15 = v1
    
    # Load u2
    mov     %r9, %rbx         # rbx = u2
    
    # Load v2 from stack (original [rsp+8], which is now at [rsp - 56] relative to pre-sub rsp, but we've done sub $32 already)
    # Wait, I'm getting confused. Let me start fresh with a clean approach.
    
    # Let me pop everything and redo.

    # Actually, let me just write it more carefully from scratch.
    
    # I'll use a different strategy: save all arguments to local stack variables, then use registers freely.
    
    # Let me restart the function body.
    
    # First, restore rsp to what it was after the pushes
    add     $96, %rsp         # Undo the two subs (32 + 64)
    
    # Now rsp is at the point after the 8 pushes
    # Load all original arguments into local variables
    
    # Allocate 96 bytes for local variables
    sub     $96, %rsp
    
    # Local variable layout:
    # [rsp+0]  = n
    # [rsp+8]  = A
    # [rsp+16] = u1
    # [rsp+24] = v1
    # [rsp+32] = u2
    # [rsp+40] = v2
    # [rsp+48] = w
    # [rsp+56] = x
    # [rsp+64] = y
    # [rsp+72] = z
    # [rsp+80] = alpha
    # [rsp+88] = beta
    
    # Store n
    mov     %rdi, %rax
    mov     %rax, (%rsp)
    
    # Store A
    mov     %rdx, (%rsp+8)
    
    # Store u1
    mov     %rcx, (%rsp+16)
    
    # Store v1
    mov     %r8, (%rsp+24)
    
    # Store u2
    mov     %r9, (%rsp+32)
    
    # Load and store v2 (was at [rsp+64] before the sub, but now... let me think)
    # After 8 pushes, the stack pointer is 64 bytes below the original.
    # The original stack had:
    #   [orig_rsp+0] = return address
    #   [orig_rsp+8] = v2
    #   [orig_rsp+16] = w
    #   [orig_rsp+24] = x
    #   [orig_rsp+32] = y
    #   [orig_rsp+40] = z
    # After 8 pushes, rsp = orig_rsp + 64
    # So v2 is at [rsp - 56], w at [rsp - 48], x at [rsp - 40], y at [rsp - 32], z at [rsp - 24]
    # But I just did sub $96, so now rsp = orig_rsp + 64 - 96 = orig_rsp - 32
    # So v2 is at [rsp + 32 + 8] = [rsp + 40]? Let me recalculate.
    # orig_rsp = rsp_current + 96 - 64 = rsp_current + 32
    # v2 at orig_rsp + 8 = rsp_current + 32 + 8 = rsp_current + 40
    # w at orig_rsp + 16 = rsp_current + 48
    # x at orig_rsp + 24 = rsp_current + 56
    # y at orig_rsp + 32 = rsp_current + 64
    # z at orig_rsp + 40 = rsp_current + 72
    
    # So:
    mov     40(%rsp), %rax
    mov     %rax, (%rsp+40)    # v2
    mov     48(%rsp), %rax
    mov     %rax, (%rsp+48)    # w
    mov     56(%rsp), %rax
    mov     %rax, (%rsp+56)    # x
    mov     64(%rsp), %rax
    mov     %rax, (%rsp+64)    # y
    mov     72(%rsp), %rax
    mov     %rax, (%rsp+72)    # z
    
    # Store alpha and beta
    movsd   %xmm0, (%rsp+80)   # alpha
    movsd   %xmm1, (%rsp+88)   # beta
    
    # Now load all local variables into registers
    mov     (%rsp), %r12       # r12 = n
    mov     (%rsp+8), %r13     # r13 = A
    mov     (%rsp+16), %r14    # r14 = u1
    mov     (%rsp+24), %r15    # r15 = v1
    mov     (%rsp+32), %rbx    # rbx = u2
    mov     (%rsp+40), %r10    # r10 = v2
    mov     (%rsp+48), %r11    # r11 = w
    mov     (%rsp+56), %rbp    # rbp = x
    mov     (%rsp+64), %r8     # r8 = y (using r8 since it's caller-saved but we're in a callee-saved context, wait r8 is caller-saved in x86-64 SysV? No, r8-r11 are caller-saved. Let me use r12-r15 and rbx, rbp, r10, r11)
    # Actually, r8 and r9 are caller-saved. I should use callee-saved registers for long-lived values.
    # Callee-saved: rbp, rbx, r12-r15
    # I'm using: r12, r13, r14, r15, rbx, rbp, r10, r11
    # r10 and r11 are caller-saved! I need to be careful.
    # Let me use only callee-saved registers for pointers that persist across calls.
    # But I'm not calling any functions, so caller-saved registers are fine as long as I don't clobber them unexpectedly.
    # However, the SSE registers xmm6-xmm15 are callee-saved, xmm0-xmm5 are caller-saved.
    # I'll be careful with which registers I use.
    
    # For y and z, I'll load them into r10 and r11 (even though caller-saved, I won't call anything)
    # Actually, let me just use the stack for y and z pointers to avoid confusion.
    # I'll load y and z from the local stack when needed.
    
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # r12 = n, r13 = A, r14 = u1, r15 = v1, rbx = u2, r10 = v2
    
.Lrow1:
    xor     %rax, %rax        # i = 0

.Lrow1_loop:
    movsd   (%r14, %rax, 8), %xmm2   # xmm2 = u1[i]
    movsd   (%rbx, %rax, 8), %xmm3   # xmm3 = u2[i]

    xor     %rdx, %rdx        # j = 0

.Lcol1_loop:
    movsd   (%r15, %rdx, 8), %xmm4   # xmm4 = v1[j]
    movsd   (%r10, %rdx, 8), %xmm5   # xmm5 = v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    movsd   %xmm2, %xmm6      # xmm6 = u1[i]
    mulsd   %xmm4, %xmm6      # xmm6 = u1[i]*v1[j]
    movsd   %xmm3, %xmm7      # xmm7 = u2[i]
    mulsd   %xmm5, %xmm7      # xmm7 = u2[i]*v2[j]
    addsd   %xmm6, %xmm7      # xmm7 = u1[i]*v1[j] + u2[i]*v2[j]

    # Address of A[i][j] = A + (i*n + j)*8
    # Use r12 for n, rax for i, rdx for j
    # Compute offset = i*n + j
    mov     %rax, %rsi
    imul    %r12, %rsi        # rsi = i*n
    add     %rdx, %rsi        # rsi = i*n + j
    lea     (%r13, %rsi, 8), %r9   # r9 = &A[i][j] (r9 is caller-saved, that's fine)

    movsd   (%r9), %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%r9)

    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lcol1_loop

    inc     %rax
    cmp     %r12, %rax
    jb      .Lrow1_loop

    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    # Load beta
    movsd   (%rsp+88), %xmm1  # beta
    
    # Load y pointer
    mov     (%rsp+64), %r8    # r8 = y (caller-saved, but we're not calling anything)
    
    xor     %rax, %rax        # i = 0

.Lrow2_loop:
    xorpd   %xmm2, %xmm2      # sum = 0
    xor     %rdx, %rdx        # j = 0

.Lcol2_loop:
    # A[j][i] is at A + (j*n + i)*8
    mov     %rdx, %rsi
    imul    %r12, %rsi        # rsi = j*n
    add     %rax, %rsi        # rsi = j*n + i
    lea     (%r13, %rsi, 8), %r9  # r9 = &A[j][i]

    movsd   (%r9), %xmm3      # xmm3 = A[j][i]
    movsd   (%r8, %rdx, 8), %xmm4   # xmm4 = y[j]
    mulsd   %xmm4, %xmm3      # xmm3 = A[j][i] * y[j]
    addsd   %xmm3, %xmm2      # sum += A[j][i] * y[j]

    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lcol2_loop

    # x[i] += beta * sum
    mulsd   %xmm1, %xmm2      # xmm2 = beta * sum
    lea     (%rbp, %rax, 8), %r9  # r9 = &x[i]
    movsd   (%r9), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9)

    inc     %rax
    cmp     %r12, %rax
    jb      .Lrow2_loop

    # Phase 3: x[i] += z[i]
    # Load z pointer
    mov     (%rsp+72), %r8    # r8 = z
    
    xor     %rax, %rax        # i = 0

.Lrow3_loop:
    lea     (%rbp, %rax, 8), %r9  # r9 = &x[i]
    lea     (%r8,  %rax, 8), %rsi # rsi = &z[i]
    movsd   (%rsi), %xmm2
    movsd   (%r9), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9)

    inc     %rax
    cmp     %r12, %rax
    jb      .Lrow3_loop

    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # Load alpha
    movsd   (%rsp+80), %xmm1  # alpha
    
    xor     %rax, %rax        # i = 0

.Lrow4_loop:
    xorpd   %xmm2, %xmm2      # sum = 0
    xor     %rdx, %rdx        # j = 0

.Lcol4_loop:
    # A[i][j] is at A + (i*n + j)*8
    mov     %rax, %rsi
    imul    %r12, %rsi        # rsi = i*n
    add     %rdx, %rsi        # rsi = i*n + j
    lea     (%r13, %rsi, 8), %r9   # r9 = &A[i][j]

    movsd   (%r9), %xmm3      # xmm3 = A[i][j]
    lea     (%rbp, %rdx, 8), %rsi  # rsi = &x[j]
    movsd   (%rsi), %xmm4     # xmm4 = x[j]
    mulsd   %xmm4, %xmm3      # xmm3 = A[i][j] * x[j]
    addsd   %xmm3, %xmm2      # sum += A[i][j] * x[j]

    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lcol4_loop

    # w[i] += alpha * sum
    mulsd   %xmm1, %xmm2      # xmm2 = alpha * sum
    lea     (%r11, %rax, 8), %r9   # r9 = &w[i]
    movsd   (%r9), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9)

    inc     %rax
    cmp     %r12, %rax
    jb      .Lrow4_loop

    # Epilogue
    add     $96, %rsp
    pop     %r10
    pop     %r11
    pop     %rbx
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    pop     %rbp
    ret

    .size   gemver, .-gemver
    .ident  "GCC: (x86_64)"
