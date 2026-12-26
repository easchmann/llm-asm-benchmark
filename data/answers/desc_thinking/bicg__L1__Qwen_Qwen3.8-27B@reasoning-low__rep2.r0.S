    .globl bicg
    .type bicg, @function

bicg:
    push   rbp
    mov    rbp, rsp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15

    mov    r10, [rbp+16]      ; r10 = r (7th argument)
    mov    rbx, rdi            ; rbx = m
    mov    r11, rcx            ; r11 = s base
    mov    r14, rsi            ; r14 = n
    ; rdx = A base, r8 = q base, r9 = p base

    ; === Phase 1: zero s[0..m-1] ===
    mov    r12, rbx
    shr    r12, 2              ; r12 = m / 4 (full 256-bit stores)
    mov    r13, rbx
    and    r13, r13, 3         ; r13 = m % 4 (remainder)
    vpxor  ymm0, ymm0, ymm0
    mov    rcx, r11
.L_zero_vec:
    test   r12, r12
    jz     .L_zero_rem
    vmovupd ymm0, (rcx)
    add    rcx, $32
    dec    r12
    jmp    .L_zero_vec
.L_zero_rem:
.L_zero_rem_loop:
    test   r13, r13
    jz     .L_phase1_done
    movq   (rcx), $0
    add    rcx, $8
    dec    r13
    jmp    .L_zero_rem_loop
.L_phase1_done:

    ; === Phase 2: for each row i, compute q[i] and accumulate s ===
    mov    rax, $0             ; row index i
.L_outer:
    cmp    rax, r14
    jge    .L_done

    ; r12 = &A[i][0]
    mov    r12, rax
    imul   r12, rbx            ; r12 = i * m
    lea    r12, (rdx, r12, 8) ; r12 = &A[i*m]

    movsd  (r10, rax, 8), xmm1 ; xmm1 = r[i]
    vpxor  ymm2, ymm2, ymm2    ; ymm2 = dot product accumulator (4 lanes)
    xorps  xmm0, xmm0          ; xmm0 = scalar dot product accumulator (tail)

    mov    rsi, r9             ; rsi = p element pointer
    mov    r15, r11            ; r15 = s element pointer
    mov    r13, rbx            ; r13 = number of elements remaining

.L_inner:
    cmp    r13, $4
    jb     .L_inner_tail

    ; --- process 4 doubles at a time ---
    vmovupd (r12), ymm3        ; ymm3 = A[i][j..j+3]
    vmovupd (rsi), ymm4        ; ymm4 = p[j..j+3]
    vmulpd  ymm4, ymm3, ymm5  ; ymm5 = A[i][j..j+3] * p[j..j+3]
    vaddpd  ymm5, ymm2, ymm2  ; ymm2 += A[i][j..j+3] * p[j..j+3]

    vbroadcastsd xmm1, ymm6   ; ymm6 = r[i] broadcast to all 4 lanes
    vmulpd  ymm6, ymm3, ymm6  ; ymm6 = A[i][j..j+3] * r[i]
    vaddpd  ymm6, (r15), ymm7 ; ymm7 = s[j..j+3] + A[i][j..j+3]*r[i]
    vmovupd ymm7, (r15)       ; store updated s

    add    r12, $32
    add    rsi, $32
    add    r15, $32
    sub    r13, $4
    jmp    .L_inner

.L_inner_tail:
    test   r13, r13
    jz     .L_inner_done
    movsd  (r12), xmm3         ; xmm3 = A[i][j]
    movsd  (rsi), xmm4         ; xmm4 = p[j]
    mulsd  xmm3, xmm4          ; xmm4 = p[j] * A[i][j]
    addsd  xmm4, xmm0          ; xmm0 += p[j] * A[i][j]
    mulsd  xmm1, xmm3          ; xmm3 = A[i][j] * r[i]  (xmm3 still holds A[i][j])
    addsd  xmm3, (r15)         ; s[j] += A[i][j] * r[i]
    add    r12, $8
    add    rsi, $8
    add    r15, $8
    dec    r13
    jmp    .L_inner_tail

.L_inner_done:
    ; --- horizontal sum of ymm2, plus scalar tail xmm0 ---
    vextractf128 ymm2, $1, xmm3  ; xmm3 = [c, d]
    vextractf128 ymm2, $0, xmm4  ; xmm4 = [a, b]
    addpd    xmm3, xmm4          ; xmm4 = [a+c, b+d]
    movhlps  xmm4, xmm5          ; xmm5_low = b+d
    addsd    xmm4, xmm5          ; xmm5_low = (a+c) + (b+d)
    addsd    xmm0, xmm5          ; xmm5_low += scalar tail
    movsd    xmm5, (r8, rax, 8) ; q[i] = dot product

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
