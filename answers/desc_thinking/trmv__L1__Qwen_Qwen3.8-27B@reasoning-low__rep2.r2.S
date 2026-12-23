.code64
.globl trmv
.type trmv, @function

trmv:
    test rdi, rdi
    jz .Ldone

    mov r8, rdi          # n
    mov r9, rsi          # L
    mov r10, rdx         # x
    mov r11, rcx         # y
    xor rax, rax         # i = 0

.Louter:
    # rdx = &L[i*n]
    mov rdx, rax
    imul rdx, r8
    lea rdx, [r9 + rdx*8]

    # dot product length = i+1
    mov rdi, rax
    inc rdi

    vxorpd ymm0, ymm0, ymm0

    # rsi = number of 8-element groups, rdi = remainder
    mov rsi, rdi
    shr rsi, 3
    and rdi, 7

    mov rcx, r10         # rcx points to x[0]

    test rsi, rsi
    jz .Lscalar

.Lvec:
    vmovupd ymm1, [rdx]        # ymm1 = L[i][j..j+7]
    vmovupd ymm2, [rcx]        # ymm2 = x[j..j+7]
    vmulpd ymm1, ymm1, ymm2   # ymm1 = L * x
    vaddpd ymm0, ymm0, ymm1   # ymm0 += L * x
    add rdx, 64
    add rcx, 64
    dec rsi
    jnz .Lvec

.Lscalar:
    test rdi, rdi
    jz .Lhsum

.Lsc:
    vmovsd xmm1, [rdx]         # xmm1 = L[i][j]
    vmovsd xmm2, [rcx]         # xmm2 = x[j]
    vmulsd xmm1, xmm1, xmm2   # xmm1 = L[i][j] * x[j]
    vaddsd xmm0, xmm0, xmm1   # ymm0[0] += product
    add rdx, 8
    add rcx, 8
    dec rdi
    jnz .Lsc

.Lhsum:
    # Horizontal sum: reduce 8 doubles in ymm0 to xmm0[0]
    vmovhpd xmm1, ymm0         # xmm1 = [d4, d5, d6, d7]
    vaddpd xmm1, xmm1, xmm0   # xmm1 = [d0+d4, d1+d5, d2+d6, d3+d7]
    vmovhpd xmm0, xmm1         # xmm0 = [s2, s3]
    vaddpd xmm0, xmm0, xmm1   # xmm0 = [s0+s2, s1+s3]
    vmovhpd xmm1, xmm0         # xmm1 low = s1+s3
    vaddsd xmm0, xmm0, xmm1   # xmm0[0] = (s0+s2)+(s1+s3)

    # Store y[i]
    lea rdx, [r11 + rax*8]
    movsd rdx, xmm0

    inc rax
    cmp rax, r8
    jne .Louter

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
