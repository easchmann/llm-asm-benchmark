.code64
.globl bicg
.type bicg, @function

bicg:
    mov    r10, rdi
    mov    r11, rsi
    mov    r12, rdx
    mov    r13, rcx
    mov    r14, r8
    mov    r15, r9
    mov    rbx, [rsp+8]

    push   rbp
    mov    rbp, rsp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15

    # Phase 1: zero s[0..m-1]
    mov    rax, r10
    shr    rax, $2
    mov    rcx, r10
    and    rcx, $3

    vpxor  ymm0, ymm0, ymm0
    mov    rsi, r13

.L_zero_vec:
    test   rax, rax
    jz     .L_zero_tail
    vmovupd ymm0, (rsi)
    add    rsi, $32
    dec    rax
    jmp    .L_zero_vec

.L_zero_tail:
    test   rcx, rcx
    jz     .L_phase2
.L_zero_tail_loop:
    movq   (rsi), xmm0
    add    rsi, $8
    dec    rcx
    jnz    .L_zero_tail_loop

.L_phase2:
    xor    rax, rax

.L_outer:
    cmp    rax, r11
    jge    .L_done

    # rsi = &A[i][0]
    mov    rcx, rax
    imul   rcx, r10
    lea    rsi, [r12 + rcx*8]

    # xmm2 = r[i]
    movsd  xmm2, (rbx, rax*8)

    # Initialize accumulators
    vpxor  ymm0, ymm0, ymm0
    vpxor  xmm1, xmm1, xmm1

    # Setup inner loop pointers
    mov    rdx, r15
    mov    r8,  r13
    mov    r9,  r10

.L_inner:
    cmp    r9, $4
    jb     .L_inner_tail

    vmovupd ymm3, (rsi)
    vmovupd ymm4, (rdx)

    vmulpd  ymm5, ymm3, ymm4
    vaddpd  ymm0, ymm0, ymm5

    vbroadcastsd ymm6, xmm2
    vmulpd  ymm6, ymm6, ymm3
    vaddpd  ymm6, ymm6, (r8)
    vmovupd (r8), ymm6

    add    rsi, $32
    add    rdx, $32
    add    r8,  $32
    sub    r9, $4
    jmp    .L_inner

.L_inner_tail:
    test   r9, r9
    jz     .L_inner_done

    movsd  xmm3, (rsi)
    movsd  xmm4, (rdx)
    mulsd  xmm4, xmm3
    addsd  xmm1, xmm4

    mulsd  xmm3, xmm2
    addsd  xmm3, (r8)
    movsd  (r8), xmm3

    add    rsi, $8
    add    rdx, $8
    add    r8,  $8
    dec    r9
    jmp    .L_inner_tail

.L_inner_done:
    # Horizontal sum of ymm0 + scalar tail xmm1
    vextractf128 xmm3, ymm0, 1
    vextractf128 xmm4, ymm0, 0
    addpd    xmm3, xmm4
    movhlps  xmm5, xmm3
    addsd    xmm3, xmm5
    addsd    xmm3, xmm1
    movsd    (r14, rax*8), xmm3

    inc    rax
    jmp    .L_outer

.L_done:
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret

    .size bicg, (. - bicg)
