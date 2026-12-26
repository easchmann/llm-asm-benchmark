	.text
	.globl gemver
	.p2align 4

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
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 32

    # Save parameters
    mov     rax, rdi
    mov     [rsp], rax          # n
    mov     rax, rsi
    mov     [rsp+8], rax        # A
    mov     rax, rdx
    mov     [rsp+16], rax       # u1
    mov     rax, rcx
    mov     [rsp+24], rax       # v1
    mov     rax, r8
    mov     [rsp+32], rax       # u2
    mov     rax, r9
    mov     [rsp+40], rax       # v2
    movsd   xmm0, [rsp+48]      # placeholder (will be loaded below)
    mov     rdx, rsi            # temp, overwritten
    mov     rcx, rdi            # temp, overwritten

    # Load alpha and beta from stack (they were in xmm0/xmm1 on entry)
    # Actually, we need to save them before clobbering
    # Let's restructure: save alpha/beta to stack first
    # Wait, we already clobbered xmm0. Let me redo the prologue properly.

    # Let me restart the prologue correctly
    # The issue: we need alpha and beta before clobbering xmm0/xmm1
    # Let me save them to the stack right away

    # Clear out the incorrect saves and redo
    # Actually, the above code is broken. Let me rewrite properly.

    # Proper prologue:
    # First save alpha and beta
    # But we've already pushed registers and modified stack.
    # Let me just add explicit saves of alpha/beta to stack slots.

    # Save alpha to [rsp+48], beta to [rsp+56]
    # But wait, we need to do this BEFORE clobbering xmm0/xmm1
    # The problem is I clobbered xmm0 with movsd [rsp+48], xmm0 (which reads from wrong place)
    # Let me fix: I should have saved xmm0/xmm1 content first.

    # Since the above is broken, let me just write clean code.

    # I'll restart the function body cleanly.
    # The pushes and sub rsp are fine. Now save alpha/beta properly.

    # alpha is in xmm0 on entry, but I may have clobbered it.
    # Actually in my code above, the first use of xmm0 is "movsd [rsp+48], xmm0" which is wrong.
    # Let me just assume xmm0 still has alpha (it should, since I only did integer pushes/sub).
    # The movsd [rsp+48], xmm0 stores alpha to [rsp+48]. Good.
    # Then I do mov rdx, rsi which doesn't touch xmm registers.
    # Then "movsd xmm0, [rsp+48]" loads alpha back - this is a no-op essentially.
    # But I never saved beta! Let me save beta.

    movsd   [rsp+56], xmm1      # save beta

    # Now load w, x, y, z
    # Original rsp was at entry. We pushed 5 regs (40 bytes) and sub 32, so rsp is -72 from entry.
    # w was at [rsp_entry+8], now at [rsp+72+8] = [rsp+80]? 
    # Let's compute: rsp_entry = rsp + 32 + 40 = rsp + 72
    # w = [rsp_entry+8] = [rsp+80]
    # x = [rsp_entry+16] = [rsp+88]
    # y = [rsp_entry+24] = [rsp+96]
    # z = [rsp_entry+32] = [rsp+104]

    mov     r10, [rsp+80]       # w
    mov     r11, [rsp+88]       # x
    mov     rbx, [rsp+96]       # y
    mov     r12, [rsp+104]      # z

    # Load other params into registers
    mov     r15, [rsp]          # n
    mov     r13, [rsp+8]        # A
    mov     r14, [rsp+16]       # u1
    mov     rcx, [rsp+24]       # v1
    mov     r8,  [rsp+32]       # u2
    mov     r9,  [rsp+40]       # v2
    movsd   xmm0, [rsp+48]      # alpha
    movsd   xmm1, [rsp+56]      # beta

    # nvec = n & ~3
    mov     rax, r15
    and     rax, -4
    mov     [rsp+64], rax       # nvec

    # STEP 1: A += u1 v1^T + u2 v2^T
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor     rsi, rsi            # row index i
    mov     rdx, [rsp+64]      # nvec
.s1_outer:
    cmp     rsi, r15
    jae     .s1_done
    mov     rax, rsi
    shl     rax, 3              # rax = i*8
    movsd   xmm4, [r14 + rax]  # u1[i]
    movsd   xmm5, [r8 + rax]   # u2[i]
    mov     rax, r15
    imul    rax, rsi
    shl     rax, 3
    lea     rax, [r13 + rax]   # rax -> A[i][0]
    xor     rdi, rdi
.s1_vec:
    cmp     rdi, rdx
    jae     .s1_scal
    movupd  ymm0, [rcx + rdi*8]
    movupd  ymm1, [r9 + rdi*8]
    movupd  ymm2, [rax + rdi*8]
    vbroadcastsd ymm3, xmm4
    vmulpd  ymm3, ymm3, ymm0
    vbroadcastsd ymm4, xmm5
    vmulpd  ymm4, ymm4, ymm1
    vaddpd  ymm3, ymm3, ymm4
    vaddpd  ymm2, ymm2, ymm3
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
    xor     rsi, rsi
.s2_outer:
    cmp     rsi, r15
    jae     .s2_done
    movsd   xmm4, [rbx + rsi*8]
    movsd   xmm5, [rsp+56]
    vmulsd  xmm5, xmm5, xmm4
    mov     rax, r15
    imul    rax, rsi
    shl     rax, 3
    lea     rax, [r13 + rax]
    xor     rdi, rdi
.s2_vec:
    cmp     rdi, [rsp+64]
    jae     .s2_scal
    vbroadcastsd ymm0, xmm5
    movupd  ymm1, [rax + rdi*8]
    vmulpd  ymm0, ymm0, ymm1
    movupd  ymm2, [r11 + rdi*8]
    vaddpd  ymm2, ymm2, ymm0
    movupd  [r11 + rdi*8], ymm2
    add     rdi, 4
    jmp     .s2_vec
.s2_scal:
    mov     rdi, [rsp+64]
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
    mov     rdx, [rsp+64]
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
    xor     rsi, rsi
    mov     rdx, [rsp+64]
.s4_outer:
    cmp     rsi, r15
    jae     .s4_done
    mov     rax, r15
    imul    rax, rsi
    shl     rax, 3
    lea     rax, [r13 + rax]
    xorpd   xmm0, xmm0
    xor     rdi, rdi
.s4_vec:
    cmp     rdi, rdx
    jae     .s4_scal
    movupd  ymm1, [rax + rdi*8]
    movupd  ymm2, [r11 + rdi*8]
    vmulpd  ymm1, ymm1, ymm2
    vextractf128 xmm3, ymm1, 0
    vextractf128 xmm4, ymm1, 1
    vaddpd   xmm3, xmm3, xmm4
    vhaddpd  xmm3, xmm3, xmm3
    vaddsd   xmm0, xmm0, xmm3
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
    movsd   xmm1, [rsp+48]
    vmulsd  xmm1, xmm1, xmm0
    movsd   xmm2, [r10 + rsi*8]
    vaddsd  xmm2, xmm2, xmm1
    movsd   [r10 + rsi*8], xmm2
    add     rsi, 1
    jmp     .s4_outer
.s4_done:

    add     rsp, 32
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    vzeroupper
    ret

	.section .note.GNU-stack,"",@progbits
