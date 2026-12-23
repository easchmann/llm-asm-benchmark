.text
.globl gemver

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V x86-64 calling convention:
#   rdi  = n
#   rsi  = A
#   rdx  = u1
#   rcx  = v1
#   r8   = u2
#   r9   = v2
#   xmm0 = alpha
#   xmm1 = beta
#   [rsp+8]  = w
#   [rsp+16] = x
#   [rsp+24] = y
#   [rsp+32] = z

gemver:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    r10
    push    r11
    sub     rsp, 40

    # Stack layout after pushes:
    # [rbp-8]  = rbx saved
    # [rbp-16] = r12 saved
    # [rbp-24] = r13 saved
    # [rbp-32] = r14 saved
    # [rbp-40] = r15 saved
    # [rbp-48] = r10 saved
    # [rbp-56] = r11 saved
    # [rbp-64] to [rbp-103] = red zone / locals

    # Save parameters to stack
    mov     [rbp-64], rdi       # n
    mov     [rbp-72], rsi       # A
    mov     [rbp-80], rdx       # u1
    mov     [rbp-88], rcx       # v1
    mov     [rbp-96], r8        # u2
    mov     [rbp-104], r9       # v2
    movsd   [rbp-112], xmm0     # alpha
    movsd   [rbp-120], xmm1     # beta

    # Load w, x, y, z from stack (they are at [rbp+8], [rbp+16], [rbp+24], [rbp+32]
    # because we pushed 7 registers (56 bytes) and the original args were at rsp+8, etc.)
    # Actually, after push rbp and 7 more pushes, rsp has moved by 8 (rbp) + 56 (7 regs) + 40 (sub) = 104 bytes
    # The original stack args are now at rbp+8, rbp+16, rbp+24, rbp+32 (since rbp points to the saved rbp)
    # Wait: after "push rbp; mov rbp, rsp", rbp points to the saved rbp.
    # The original rsp (at function entry) was rbp-8-56-40 = rbp-104.
    # Original args: w at entry_rsp+8 = rbp-104+8 = rbp-96
    #                x at entry_rsp+16 = rbp-104+16 = rbp-88
    #                y at entry_rsp+24 = rbp-104+24 = rbp-80
    #                z at entry_rsp+32 = rbp-104+32 = rbp-72
    # But we already stored u1..v2 at rbp-80..rbp-104. Let me re-think.

    # Let me redo the stack setup more carefully.
    # Entry: rsp points to return address. Args: w at [rsp+8], x at [rsp+16], y at [rsp+24], z at [rsp+32]
    # After: push rbp; mov rbp, rsp
    #   rbp -> saved rbp, rsp -> rbp-8? No: push rbp makes rsp = rsp-8, then rbp = rsp.
    #   So rbp points to the location where rbp was saved.
    #   Original rsp (at entry) = rbp + 8 (since push rbp decremented rsp by 8, so old rsp = new rsp + 8 = rbp + 8)
    #   So w at [old_rsp + 8] = [rbp + 16]
    #   x at [old_rsp + 16] = [rbp + 24]
    #   y at [old_rsp + 24] = [rbp + 32]
    #   z at [old_rsp + 32] = [rbp + 40]

    # Let me recompute. Actually, let's just use a simpler approach:
    # Save all parameters to local slots, then load into callee-saved regs.

    # Redo: I'll allocate enough space and store everything.
    # Let me restart the function body.

    # Pop everything we just pushed, and redo.
    # Actually, the code above is already executed. Let me just fix the stack access.

    # The original stack parameters (w, x, y, z) are at:
    # Since we did: push rbp (rsp -= 8), mov rbp, rsp
    # Then: push rbx, r12, r13, r14, r15, r10, r11 (7 pushes, rsp -= 56)
    # Then: sub rsp, 40
    # Total offset from original rsp: 8 + 56 + 40 = 104
    # So original rsp = rbp - 104 + 8? No.
    # rbp = original_rsp - 8 (after push rbp)
    # Then 7 pushes: rsp = rbp - 56
    # Then sub 40: rsp = rbp - 96
    # Original rsp (at entry) = rbp + 8
    # w at [orig_rsp + 8] = [rbp + 16]
    # x at [orig_rsp + 16] = [rbp + 24]
    # y at [orig_rsp + 24] = [rbp + 32]
    # z at [orig_rsp + 32] = [rbp + 40]

    # But we stored things at rbp-64..rbp-120, which is fine (below rbp).
    # Now load w, x, y, z from their original stack locations:
    mov     r10, [rbp+16]       # w
    mov     r11, [rbp+24]       # x
    mov     rbx, [rbp+32]       # y
    mov     r12, [rbp+40]       # z

    # Load other params into registers
    mov     r15, [rbp-64]       # n
    mov     r13, [rbp-72]       # A
    mov     r14, [rbp-80]       # u1
    mov     rcx, [rbp-88]       # v1
    mov     r8,  [rbp-96]       # u2
    mov     r9,  [rbp-104]      # v2

    # nvec = n & ~3
    mov     rax, r15
    and     rax, -4
    mov     [rbp-128], rax      # nvec

    # STEP 1: A += u1 v1^T + u2 v2^T
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor     rsi, rsi            # row index i
    mov     rdx, [rbp-128]     # nvec
.s1_outer:
    cmp     rsi, r15
    jae     .s1_done
    # i in rsi
    mov     rax, rsi
    shl     rax, 3              # rax = i*8 (byte offset for u1[i], u2[i])
    movsd   xmm4, [r14 + rax]  # u1[i]
    movsd   xmm5, [r8 + rax]   # u2[i]
    # Row pointer: A + i*n
    mov     rax, r15
    imul    rax, rsi
    shl     rax, 3
    lea     rax, [r13 + rax]   # rax -> A[i][0]
    # Vector part
    xor     rdi, rdi
.s1_vec:
    cmp     rdi, rdx
    jae     .s1_scal
    movupd  ymm0, [rcx + rdi*8]    # v1[rdi..rdi+3]
    movupd  ymm1, [r9 + rdi*8]     # v2[rdi..rdi+3]
    movupd  ymm2, [rax + rdi*8]    # A[i][rdi..rdi+3]
    vbroadcastsd ymm3, xmm4        # u1[i] broadcast
    vmulpd  ymm3, ymm3, ymm0       # u1[i] * v1[rdi..]
    vbroadcastsd ymm4, xmm5        # u2[i] broadcast
    vmulpd  ymm4, ymm4, ymm1       # u2[i] * v2[rdi..]
    vaddpd  ymm3, ymm3, ymm4       # sum
    vaddpd  ymm2, ymm2, ymm3       # A[i][rdi..] += ...
    movupd  [rax + rdi*8], ymm2
    add     rdi, 4
    jmp     .s1_vec
.s1_scal:
    mov     rdi, rdx
.s1_scal_l:
    cmp     rdi, r15
    jae     .s1_next
    movsd   xmm0, [rcx + rdi*8]
    vmulsd  xmm0, xmm4, xmm0
    movsd   xmm1, [r9 + rdi*8]
    vmulsd  xmm1, xmm5, xmm1
    vaddsd  xmm0, xmm0, xmm1
    movsd   xmm2, [rax + rdi*8]
    vaddsd  xmm2, xmm2, xmm0
    movsd   [rax + rdi*8], xmm2
    add     rdi, 1
    jmp     .s1_scal_l
.s1_next:
    add     rsi, 1
    jmp     .s1_outer
.s1_done:

    # STEP 2: x += beta * A^T y
    # For each row r: x[c] += beta * y[r] * A[r][c]
    xor     rsi, rsi            # row index r
.s2_outer:
    cmp     rsi, r15
    jae     .s2_done
    movsd   xmm4, [rbx + rsi*8] # y[r]
    movsd   xmm5, [rbp-120]     # beta
    vmulsd  xmm5, xmm5, xmm4    # xmm5 = beta * y[r]
    # Row pointer
    mov     rax, r15
    imul    rax, rsi
    shl     rax, 3
    lea     rax, [r13 + rax]   # rax -> A[r][0]
    xor     rdi, rdi
.s2_vec:
    cmp     rdi, [rbp-128]
    jae     .s2_scal
    vbroadcastsd ymm0, xmm5     # beta*y[r] broadcast
    movupd  ymm1, [rax + rdi*8]
    vmulpd  ymm0, ymm0, ymm1
    movupd  ymm2, [r11 + rdi*8]
    vaddpd  ymm2, ymm2, ymm0
    movupd  [r11 + rdi*8], ymm2
    add     rdi, 4
    jmp     .s2_vec
.s2_scal:
    mov     rdi, [rbp-128]
.s2_scal_l:
    cmp     rdi, r15
    jae     .s2_next
    movsd   xmm0, [rax + rdi*8]
    vmulsd  xmm0, xmm5, xmm0
    movsd   xmm1, [r11 + rdi*8]
    vaddsd  xmm1, xmm1, xmm0
    movsd   [r11 + rdi*8], xmm1
    add     rdi, 1
    jmp     .s2_scal_l
.s2_next:
    add     rsi, 1
    jmp     .s2_outer
.s2_done:

    # STEP 3: x += z
    xor     rdi, rdi
    mov     rdx, [rbp-128]
.s3_vec:
    cmp     rdi, rdx
    jae     .s3_scal
    movupd  ymm0, [r11 + rdi*8]
    movupd  ymm1, [r12 + rdi*8]
    vaddpd  ymm0, ymm0, ymm1
    movupd  [r11 + rdi*8], ymm0
    add     rdi, 4
    jmp     .s3_vec
.s3_scal:
    mov     rdi, rdx
.s3_scal_l:
    cmp     rdi, r15
    jae     .s3_done
    movsd   xmm0, [r11 + rdi*8]
    movsd   xmm1, [r12 + rdi*8]
    vaddsd  xmm0, xmm0, xmm1
    movsd   [r11 + rdi*8], xmm0
    add     rdi, 1
    jmp     .s3_scal_l
.s3_done:

    # STEP 4: w += alpha * A x
    # w[i] += alpha * dot(A[i][:], x)
    xor     rsi, rsi
    mov     rdx, [rbp-128]
.s4_outer:
    cmp     rsi, r15
    jae     .s4_done
    # Row pointer
    mov     rax, r15
    imul    rax, rsi
    shl     rax, 3
    lea     rax, [r13 + rax]   # rax -> A[i][0]
    # Dot product: sum over j of A[i][j] * x[j]
    xorpd   xmm0, xmm0
    xor     rdi, rdi
.s4_vec:
    cmp     rdi, rdx
    jae     .s4_scal
    movupd  ymm1, [rax + rdi*8]   # A[i][rdi..rdi+3]
    movupd  ymm2, [r11 + rdi*8]   # x[rdi..rdi+3]
    vmulpd  ymm1, ymm1, ymm2
    # Horizontal sum of 4 lanes in ymm1
    # Shift right by 256 bits (32 bytes) - use ymm shift
    # Use: vperm2f128 to get high 128 bits, then add
    vmovapd ymm3, ymm1
    vpsrlvq ymm3, ymm3, ymm0     # Can't use, let's use a simpler approach
    # Alternative: extract two xmm's and add, then reduce
    vextractf128 xmm1, ymm1, 0
    vextractf128 xmm2, ymm1, 1
    vaddpd   xmm1, xmm1, xmm2    # now 2 doubles: (a0+a2), (a1+a3)
    # Reduce 2 doubles
    # haddpd xmm1, xmm1, xmm1    -> (a0+a2+a1+a3), (a0+a2+a1+a3)
    vhaddpd  xmm1, xmm1, xmm1
    # xmm1[0] = sum of 4 products
    # Add to accumulator (xmm0 low double)
    # xmm0 is 128-bit, we only need the low 64 bits
    # Use: vaddsd xmm0, xmm0, xmm1
    vaddsd   xmm0, xmm0, xmm1
    add      rdi, 4
    jmp      .s4_vec
.s4_scal:
    mov     rdi, rdx
.s4_scal_l:
    cmp     rdi, r15
    jae     .s4_next
    movsd   xmm1, [rax + rdi*8]
    movsd   xmm2, [r11 + rdi*8]
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    add     rdi, 1
    jmp     .s4_scal_l
.s4_next:
    # w[rsi] += alpha * dot
    movsd   xmm1, [rbp-112]       # alpha
    vmulsd  xmm1, xmm1, xmm0     # alpha * dot
    movsd   xmm2, [r10 + rsi*8]  # w[rsi]
    vaddsd  xmm2, xmm2, xmm1
    movsd   [r10 + rsi*8], xmm2
    add     rsi, 1
    jmp     .s4_outer
.s4_done:

    # Epilogue
    add     rsp, 40
    pop     r11
    pop     r10
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
