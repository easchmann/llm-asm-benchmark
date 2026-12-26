.text
.globl trmv
.type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor %r8, %r8              # i = 0

.Louter:
    cmp %rdi, %r8
    jge .Lret

    # row pointer = L + i*n*8
    mov %r8, %rax
    imul %rdi, %rax            # rax = i*n
    lea (%rsi,%rax,8), %r10    # r10 = &L[i*n]

    xor %r9, %r9                # j = 0
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator

    lea 1(%r8), %r11             # r11 = i+1 (count, j range [0, i])
    mov %r11, %rax
    and $-4, %rax                # rax = count rounded down to multiple of 4

.Lvec_loop:
    cmp %rax, %r9
    jge .Lvec_done
    vmovupd (%r10,%r9,8), %ymm1
    vmovupd (%rdx,%r9,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    add $4, %r9
    jmp .Lvec_loop

.Lvec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[0] = horizontal sum

.Lscalar_loop:
    cmp %r11, %r9
    jge .Lstore
    vmovsd (%r10,%r9,8), %xmm1
    vmovsd (%rdx,%r9,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r9
    jmp .Lscalar_loop

.Lstore:
    vmovsd %xmm0, (%rcx,%r8,8)
    inc %r8
    jmp .Louter

.Lret:
    vzeroupper
    ret

.size trmv, .-trmv
