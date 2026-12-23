    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12          # r12 = n
    mov    %rsi, %r13          # r13 = m
    mov    %rdx, %rbx          # rbx = &C[i][0] (C row pointer, advanced each i)
    mov    %rcx, %rbp          # rbp = A base (reset for each row i)
    mov    %rcx, %r14          # r14 = &A[i][0] (A row-i pointer, advanced each i)
    vbroadcastsd %xmm1, %ymm5 # ymm5 = beta in all 4 lanes (low lane used scalarly)
                              # xmm0 = alpha, kept untouched for the final multiply
    xorl   %r15d, %r15d        # i = 0

.Lrow_loop:
    # ---- Phase 1: multiply first i+1 elements of C row i by beta ----
    lea    1(%r15), %rax       # rax = count = i + 1
    mov    %rbx, %r8           # r8 = &C[i][0]
.Lscale_vec:
    cmp    $4, %rax
    jb     .Lscale_tail
    vmovupd (%r8), %ymm6
    vmulpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r8)
    add    $32, %r8
    sub    $4, %rax
    jmp    .Lscale_vec
.Lscale_tail:
    test   %rax, %rax
    jz     .Lscale_done
    vmulsd (%r8), %xmm5, %xmm6
    vmovsd %xmm6, (%r8)
    add    $8, %r8
    dec    %rax
    jmp    .Lscale_tail
.Lscale_done:

    # ---- Phase 2: for j = 0..i add alpha * (A row i . A row j) to C[i][j] ----
    mov    %rbp, %r9           # r9 = &A[j][0], starts at A base
    lea    1(%r15), %rax       # rax = j-loop trip count = i + 1
    mov    %rbx, %r11          # r11 = &C[i][j]
.Lj_loop:
    # dot product of A row i (r14) and A row j (r9), length m
    vxorpd %ymm7, %ymm7, %ymm7
    mov    %r13, %r10          # r10 = k remaining
    xorl   %ecx, %ecx          # rcx = byte offset within the rows
.Ldot_vec:
    cmp    $4, %r10
    jb     .Ldot_tail
    vmovupd (%r14,%rcx), %ymm2
    vmovupd (%r9,%rcx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm7, %ymm7
    add    $32, %rcx
    sub    $4, %r10
    jmp    .Ldot_vec
.Ldot_tail:
    test   %r10, %r10
    jz     .Ldot_end
    vmovsd (%r14,%rcx), %xmm2
    vmulsd (%r9,%rcx), %xmm2, %xmm2
    vaddsd %xmm2, %xmm7, %xmm7
    add    $8, %rcx
    dec    %r10
    jmp    .Ldot_tail
.Ldot_end:
    # horizontal sum of the 4 lanes of ymm7 into the low lane of xmm3
    vextractf128 $1, %ymm7, %xmm3      # xmm3 = {L2, L3}
    vaddpd %xmm7, %xmm3, %xmm3         # xmm3 = {L0+L2, L1+L3}
    vpermilpd $1, %xmm3, %xmm4         # xmm4 = {L1+L3, L0+L2}
    vaddsd %xmm4, %xmm3, %xmm3         # low lane = grand total
    vmulsd %xmm0, %xmm3, %xmm3         # * alpha
    vaddsd (%r11), %xmm3, %xmm3        # += C[i][j]
    vmovsd %xmm3, (%r11)
    add    $8, %r11
    lea    (%r9,%r13,8), %r9           # &A[j+1][0]
    dec    %rax
    jnz    .Lj_loop

    # advance to the next row
    lea    (%rbx,%r12,8), %rbx         # &C[i+1][0]
    lea    (%r14,%r13,8), %r14         # &A[i+1][0]
    inc    %r15
    cmp    %r12, %r15
    jb     .Lrow_loop

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
    .size  syrk, .-syrk
