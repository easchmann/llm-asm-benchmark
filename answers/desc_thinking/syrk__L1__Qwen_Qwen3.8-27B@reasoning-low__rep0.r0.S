.globl syrk
.type syrk, @function
.size syrk, .-syrk

.text

syrk:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11
    push %r10
    push %r9
    push %r8

    mov %rdi, %rbx       ; n
    mov %rsi, %r12       ; m
    mov %rdx, %r13       ; C
    mov %rcx, %r14       ; A

    sub $16, %rsp
    movsd %xmm0, (%rsp)     ; alpha
    movsd %xmm1, 8(%rsp)    ; beta

    test %rbx, %rbx
    jle .Ldone

    xor %r15, %r15        ; i = 0
.Li_loop:
    ; i = %r15

    ; A_row_i = A + i*m*8
    mov %r12, %rax
    imul %r15, %rax
    lea (%r14, %rax, 8), %r8     ; %r8 = start of A row i

    ; C_row_i = C + i*n*8
    mov %rbx, %rax
    imul %r15, %rax
    lea (%r13, %rax, 8), %r11    ; %r11 = start of C row i

    ; j from 0 to i
    xor %r9, %r9            ; j = 0
.Lj_loop:
    ; j = %r9
    ; A_row_j = A + j*m*8
    mov %r12, %rax
    imul %r9, %rax
    lea (%r14, %rax, 8), %r10    ; %r10 = start of A row j

    ; Compute dot = sum_k A[i][k] * A[j][k] using AVX
    vzeroaps %ymm0

    mov %r8, %rcx           ; %rcx = current pointer into A row i
    mov %r10, %rdx          ; %rdx = current pointer into A row j

    ; Process m/4 groups of 4 elements
    mov %r12, %rax
    shr %rax, 2             ; %rax = m/4
    test %rax, %rax
    jz .Lk_remainder

.Lk_inner:
    vmovupd (%rcx), %ymm1
    vmulsd (%rdx), %ymm1
    vaddsd %ymm1, %ymm0
    add $32, %rcx
    add $32, %rdx
    dec %rax
    jnz .Lk_inner

.Lk_remainder:
    ; Process remaining m%4 elements scalar
    mov %r12, %rax
    and $3, %rax            ; %rax = m % 4
    test %rax, %rax
    jz .Lk_done

.Lk_rem_loop:
    movsd (%rcx), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    add $8, %rcx
    add $8, %rdx
    dec %rax
    jnz .Lk_rem_loop

.Lk_done:
    ; Horizontal sum: ymm0 = [p0, p1, p2, p3] -> scalar p0+p1+p2+p3
    vextractf128 $1, %ymm0, %ymm1   ; ymm1 = [p2, p3, 0, 0]
    vaddsd %ymm1, %ymm0             ; ymm0 = [p0+p2, p1+p3, 0, 0]
    vshufpd $1, %xmm0, %xmm0       ; xmm0 = [p1+p3, p0+p2]
    vaddsd %xmm0, %xmm0            ; xmm0 = [p0+p1+p2+p3, ...]

    ; C[i][j] = beta * C[i][j] + alpha * dot
    mov %r9, %rax
    lea (%r11, %rax, 8), %rax      ; %rax = &C[i][j]

    movsd 16(%rsp), %xmm1        ; alpha
    mulsd %xmm0, %xmm1           ; xmm1 = alpha * dot
    movsd 8(%rsp), %xmm2         ; beta
    mulsd (%rax), %xmm2          ; xmm2 = beta * C[i][j]
    addsd %xmm1, %xmm2           ; xmm2 = beta*C[i][j] + alpha*dot
    movsd %xmm2, (%rax)          ; store result

    ; Next j
    inc %r9
    cmp %r15, %r9
    jle .Lj_loop

    ; Next i
    inc %r15
    cmp %rbx, %r15
    jlt .Li_loop

.Ldone:
    add $16, %rsp
    pop %r8
    pop %r9
    pop %r10
    pop %r11
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
