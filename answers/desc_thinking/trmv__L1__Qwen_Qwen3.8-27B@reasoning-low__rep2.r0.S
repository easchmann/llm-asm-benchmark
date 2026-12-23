.globl trmv
.type trmv, @function

trmv:
    test rdi, rdi
    jz .Ldone

    mov r8, rdi          ; n
    mov r9, rsi          ; L
    mov r10, rdx         ; x
    mov r11, rcx         ; y

    xor rax, rax         ; i = 0

.Louter:
    ; rdx = &L[i][0]
    mov rdx, rax
    imul rdx, r8
    lea rdx, [r9 + rdx*8]

    ; rdi = i+1 (dot product length)
    mov rdi, rax
    inc rdi

    xorpd ymm0, ymm0

    ; Split length into groups of 8 + remainder
    mov rsi, rdi
    shr rsi, 3           ; rsi = (i+1) / 8
    and rdi, 7           ; rdi = (i+1) % 8

    mov rcx, r10         ; rcx = x pointer for inner loop

    test rsi, rsi
    jz .Lscalar

.Lvec:
    vmovupd ymm1, [rdx]
    vmovupd ymm2, [rcx]
    vmulpd ymm1, ymm2
    addpd ymm0, ymm1
    add rdx, 64
    add rcx, 64
    dec rsi
    jnz .Lvec

.Lscalar:
    test rdi, rdi
    jz .Lhsum

.Lsc:
    vmovsd xmm1, [rdx]
    vmovsd xmm2, [rcx]
    mulsd xmm1, xmm2
    addsd ymm0, xmm1
    add rdx, 8
    add rcx, 8
    dec rdi
    jnz .Lsc

.Lhsum:
    ; Horizontal sum: 8 doubles -> 1
    vpshufd ymm1, ymm0, 0xF0    ; ymm1[0:3] = ymm0[4:7]
    addpd ymm0, ymm1            ; ymm0[0:3] = 4 partial sums

    vpshufd ymm1, ymm0, 0x50    ; ymm1[0:1] = ymm0[2:3]
    addpd ymm0, ymm1            ; ymm0[0:1] = 2 partial sums

    movhpd xmm1, ymm0           ; xmm1[0] = ymm0[1]
    movsd  xmm0, ymm0           ; xmm0[0] = ymm0[0]
    addsd  xmm0, xmm1           ; xmm0[0] = total

    ; Store y[i]
    lea rdx, [r11 + rax*8]
    movsd [rdx], xmm0

    inc rax
    cmp rax, r8
    jne .Louter

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
