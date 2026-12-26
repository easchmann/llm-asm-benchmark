    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Arguments (System V AMD64):
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = s
    #   r8  = q
    #   r9  = p
    #   stack: r

    # --- Zero out s ---
    mov     rcx, rcx            # reload s into rcx? Let's use different regs.
    # registers: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p
    # r is at 8(%rsp) [return addr pushed]

    # Set s[0..m-1] = 0
    xor     edi, edi            # careful, we need m. Save m first.
    # Let's restructure: save m,n to stack-local via set of caller-saved.
    # Actually we can just use registers carefully.

    # Save m and n to callee-saved regs to free things up.
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    # Stack layout now: return addr at 40(%rsp), r at 48(%rsp)
    mov     r12, rdi            # r12 = m
    mov     r13, rsi            # r13 = n
    mov     r14, rdx            # r14 = A
    mov     r15, rcx            # r15 = s
    # r8 = q, r9 = p stay.

    mov     rbx, 48(%rsp)       # rbx = r (after 5 pushes: 8 ret + 40 pushes = 48)

    # ---- Zero s ----
    mov     rcx, r12            # rcx = m
    mov     rdi, r15            # rdi = s
    xor     eax, eax
    # Use AVX first for multiples of 4 (32 bytes = 4 doubles)
    mov     rcx, r12
    cmp     rcx, 4
    jb      .Lzero_scalar

    mov     rdx, rcx
    shr     rdx, 2              # number of 4-double blocks
    vpxor   ymm0, ymm0, ymm0
    mov     rdi, r15
.Lzero_vec:
    vmovupd ymmword ptr [rdi], ymm0
    add     rdi, 32
    dec     rdx
    jnz     .Lzero_vec
    and     rcx, 3
    jz      .Lzero_done
.Lzero_scalar:
    mov     rdi, r15
    mov     rax, r12
    sub     rax, rcx            # offset already written
    lea     rdi, [r15 + rax*8]
.Lzero_loop:
    mov     qword ptr [rdi], 0
    add     rdi, 8
    dec     rcx
    jnz     .Lzero_loop
.Lzero_done:

    # ---- Main loops ----
    # r12 = m, r13 = n, r14 = A, r15 = s, r8 = q, r9 = p, rbx = r

    xor     edi, edi            # edi = i (row index), 32-bit
    # rdi now used as i.

.Lrow_loop:
    cmp     rdi, r13
    jge     .Ldone

    # Compute row pointer base = A + i*m*8
    mov     rax, rdi
    imul    rax, r12            # rax = i*m
    lea     rdx, [r14 + rax*8]  # rdx = &A[i][0]

    # r_val = r[i]
    mov     rcx, rdi
    vbroadcastsd ymm5, [rbx + rcx*8]   # ymm5 = r[i] broadcast

    # --- q[i] = sum_j A[i][j]*p[j] ---
    # Use 4x unrolled vector reduction over j.
    vxorpd  ymm0, ymm0, ymm0     # acc0 = 4 partial sums for q
    vxorpd  ymm1, ymm1, ymm1     # acc1
    vxorpd  ymm2, ymm2, ymm2     # acc2
    vxorpd  ymm3, ymm3, ymm3     # acc3

    xor     rax, rax             # j = 0

    mov     r10, r12
    shr     r10, 4               # number of 16-double blocks

    test    r10, r10
    jz      .Lq_tail_vec

.Lq_vec:
    vmovupd ymm4, [rdx + rax*8]      # A row j..j+3
    vmovupd ymm6, [r9  + rax*8]      # p[j..j+3]
    vfmadd231pd ymm0, ymm4, ymm6

    vmovupd ymm4, [rdx + rax*8 + 32]
    vmovupd ymm6, [r9  + rax*8 + 32]
    vfmadd231pd ymm1, ymm4, ymm6

    vmovupd ymm4, [rdx + rax*8 + 64]
    vmovupd ymm6, [r9  + rax*8 + 64]
    vfmadd231pd ymm2, ymm4, ymm6

    vmovupd ymm4, [rdx + rax*8 + 96]
    vmovupd ymm6, [r9  + rax*8 + 96]
    vfmadd231pd ymm3, ymm4, ymm6

    add     rax, 16
    dec     r10
    jnz     .Lq_vec

    # combine 4 accumulators
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2

.Lq_tail_vec:
    # process remaining in chunks of 4
    mov     r10, r12
    sub     r10, rax
.Lq_tail4:
    cmp     r10, 4
    jb      .Lq_tail1
    vmovupd ymm4, [rdx + rax*8]
    vmovupd ymm6, [r9  + rax*8]
    vfmadd231pd ymm0, ymm4, ymm6
    add     rax, 4
    sub     r10, 4
    jmp     .Lq_tail4

.Lq_tail1:
    test    r10, r10
    jz      .Lq_reduce
    vmovsd  xmm4, [rdx + rax*8]
    vmovsd  xmm6, [r9  + rax*8]
    vfmadd231sd xmm0, xmm4, xmm6
    add     rax, 8
    dec     r10
    jmp     .Lq_tail1

.Lq_reduce:
    # horizontal sum of ymm0 -> q[i]
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vunpckhpd xmm1, xmm0, xmm0
    vaddsd  xmm0, xmm0, xmm1
    vmovsd  [r8 + rdi*8], xmm0

    # --- s[j] += r[i]*A[i][j] for all j ---
    # ymm5 = r[i] broadcast
    xor     rax, rax             # j = 0
    mov     r10, r12
    shr     r10, 4

    test    r10, r10
    jz      .Ls_tail_vec

.Ls_vec:
    vmovupd ymm0, [r15 + rax*8]
    vmovupd ymm4, [rdx + rax*8]
    vfmadd231pd ymm0, ymm4, ymm5
    vmovupd [r15 + rax*8], ymm0

    vmovupd ymm0, [r15 + rax*8 + 32]
    vmovupd ymm4, [rdx + rax*8 + 32]
    vfmadd231pd ymm0, ymm4, ymm5
    vmovupd [r15 + rax*8 + 32], ymm0

    vmovupd ymm0, [r15 + rax*8 + 64]
    vmovupd ymm4, [rdx + rax*8 + 64]
    vfmadd231pd ymm0, ymm4, ymm5
    vmovupd [r15 + rax*8 + 64], ymm0

    vmovupd ymm0, [r15 + rax*8 + 96]
    vmovupd ymm4, [rdx + rax*8 + 96]
    vfmadd231pd ymm0, ymm4, ymm5
    vmovupd [r15 + rax*8 + 96], ymm0

    add     rax, 16
    dec     r10
    jnz     .Ls_vec

.Ls_tail_vec:
    mov     r10, r12
    sub     r10, rax
.Ls_tail4:
    cmp     r10, 4
    jb      .Ls_tail1
    vmovupd ymm0, [r15 + rax*8]
    vmovupd ymm4, [rdx + rax*8]
    vfmadd231pd ymm0, ymm4, ymm5
    vmovupd [r15 + rax*8], ymm0
    add     rax, 4
    sub     r10, 4
    jmp     .Ls_tail4

.Ls_tail1:
    test    r10, r10
    jz      .Lnext_row
    vmovsd  xmm0, [r15 + rax*8]
    vmovsd  xmm4, [rdx + rax*8]
    vfmadd231sd xmm0, xmm4, xmm5
    vmovsd  [r15 + rax*8], xmm0
    add     rax, 8
    dec     r10
    jmp     .Ls_tail1

.Lnext_row:
    inc     rdi
    jmp     .Lrow_loop

.Ldone:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
    .size bicg, .-bicg
