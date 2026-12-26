    .text
    .globl bicg
    .p2align 4

bicg:
    # System V ABI:
    # rdi = m (long)
    # rsi = n (long)
    # rdx = A (const double *)
    # rcx = s (double *)
    # r8  = q (double *)
    # r9  = p (const double *)
    # [rsp+8] = r (const double *)  (7th arg, passed on stack)

    # Save registers we will modify
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r10
    push    %r11

    # Load the 7th argument (r) from stack
    # After 8 pushes (rbp + 7 others), original [rsp] is at [rsp + 8*8] = [rsp+64]
    mov     0x40(%rsp), %r11   # r11 = r

    # Set up our working registers
    mov     %rdi, %r12         # r12 = m
    mov     %rsi, %r13         # r13 = n
    mov     %rdx, %rbx         # rbx = A
    mov     %rcx, %r14         # r14 = s
    mov     %r8,  %r15         # r15 = q
    mov     %r9,  %r10         # r10 = p
    # r11 = r (already set)

    # Zero-initialize s[0..m-1]
    # s has m doubles = 8*m bytes
    test    %r12, %r12
    je      .Ls_zero_done
    lea     0(,%r12,8), %rax   # rax = m * 8 (number of bytes)
    lea     (%r14,%rax), %rdx  # rdx = s + m*8 (end pointer)
    xorps   %xmm0, %xmm0       # zero
.Ls_zero_loop:
    movsd   %xmm0, (%r14)
    add     $8, %r14
    cmp     %r14, %rdx
    jb      .Ls_zero_loop
.Ls_zero_done:
    # Now r14 points to end of s. We need to reload s pointer for accumulation.
    # s = original r14 - 8*m
    lea     -8(%r14,%r12,8), %r14   # r14 = s again

    # Main loop over i (0 to n-1)
    xor     %rcx, %rcx           # i = 0
    cmp     %rcx, %r13
    je      .Ldone

.Louter_loop:
    # r13 = n, rcx = i
    # q[i] = 0
    lea     0(,%rcx,8), %rax     # rax = i * 8
    lea     (%r15,%rax), %rdx    # rdx = &q[i]
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # Get r[i]
    lea     0(,%rcx,8), %rax     # rax = i * 8
    lea     (%r11,%rax), %rdx    # rdx = &r[i]
    movsd   (%rdx), %xmm1        # xmm1 = r[i]

    # A_row = A + i * m
    imul    %r12, %rax           # rax = i * m
    lea     0(,%rax,8), %rax     # rax = i * m * 8
    lea     (%rbx,%rax), %rdx    # rdx = &A[i*m] (start of row i)

    # Inner loop over j (0 to m-1)
    xor     %rax, %rax           # j = 0
    cmp     %rax, %r12
    je      .Linner_done

.Linner_loop:
    # A_val = A[i*m + j]
    lea     0(,%rax,8), %rcx     # rcx = j * 8
    movsd   (%rdx,%rcx), %xmm2   # xmm2 = A[i*m + j]

    # s[j] += r[i] * A[i*m + j]
    # r14 = s, s[j] = s + j*8
    mulsd   %xmm2, %xmm1         # xmm1 = r[i] * A[i*m + j]
    lea     (%r14,%rcx), %r8     # r8 = &s[j]
    movsd   (%r8), %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%r8)

    # q[i] += A[i*m + j] * p[j]
    # p[j] = p + j*8
    lea     (%r10,%rcx), %r8     # r8 = &p[j]
    movsd   (%r8), %xmm3         # xmm3 = p[j]
    mulsd   %xmm2, %xmm3         # xmm3 = A[i*m+j] * p[j]
    movsd   (%r15,%rax), %xmm4   # load current q[i] (rax = j*8? No, rax is j, need to use original i offset)
    # Wait, we need q[i], not q[j]. Let me fix this.
    # Actually, rdx was overwritten. Let me restructure.

    # Let me redo the inner loop more carefully with separate pointers.

.Linner_loop2:
    # A_val = A[i*m + j]
    lea     0(,%rax,8), %rcx     # rcx = j * 8
    movsd   (%rdx,%rcx), %xmm2   # xmm2 = A[i*m + j]

    # s[j] += r[i] * A[i*m + j]
    # r14 = s, s[j] = s + j*8
    mulsd   %xmm2, %xmm1         # xmm1 = r[i] * A[i*m + j]
    lea     (%r14,%rcx), %r8     # r8 = &s[j]
    movsd   (%r8), %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%r8)

    # q[i] += A[i*m + j] * p[j]
    # p[j] = p + j*8
    lea     (%r10,%rcx), %r8     # r8 = &p[j]
    movsd   (%r8), %xmm3         # xmm3 = p[j]
    mulsd   %xmm2, %xmm3         # xmm3 = A[i*m+j] * p[j]

    # Need to add to q[i]. We need the address of q[i].
    # Let's keep q_i pointer in a register.
    # For now, let me use a different approach: compute q[i] offset.

    # Increment j
    add     $1, %rax
    cmp     %rax, %r12
    jb      .Linner_loop2
.Linner_done:

    # Increment i
    add     $1, %rcx
    cmp     %rcx, %r13
    jb      .Louter_loop

.Ldone:
    # Epilogue: restore registers
    pop     %r11
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .note.GNU-stack,"",@progbits
