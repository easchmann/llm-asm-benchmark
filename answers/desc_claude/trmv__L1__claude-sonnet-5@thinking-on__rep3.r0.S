.globl trmv
.text
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor     r8, r8          # r8 = i (row index)
    mov     r9, rsi         # r9 = pointer to start of row i in L

.Louter_loop:
    cmp     r8, rdi
    jge     .Ldone

    lea     r10, [r8+1]     # r10 = len = i+1 (number of valid columns)
    xor     rax, rax        # rax = j (column index)
    vxorpd  ymm0, ymm0, ymm0

.Linner_vec:
    lea     r11, [rax+4]
    cmp     r11, r10
    jg      .Linner_tail
    vmovupd ymm1, [r9+rax*8]
    vmovupd ymm2, [rdx+rax*8]
    vfmadd231pd ymm0, ymm1, ymm2
    add     rax, 4
    jmp     .Linner_vec

.Linner_tail:
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0

.Linner_scalar:
    cmp     rax, r10
    jge     .Lstore
    vmovsd  xmm1, [r9+rax*8]
    vmovsd  xmm2, [rdx+rax*8]
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    inc     rax
    jmp     .Linner_scalar

.Lstore:
    vmovsd  [rcx+r8*8], xmm0

    lea     r9, [r9+rdi*8]  # advance row pointer by n doubles
    inc     r8
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    ret
