.code64
.globl trmv
.type trmv, @function

trmv:
    test %rdi, %rdi
    jz .Ldone

    mov %rdi, %r8          # r8 = n
    mov %rsi, %r9          # r9 = L
    mov %rdx, %r10         # r10 = x
    mov %rcx, %r11         # r11 = y
    xor %rax, %rax         # rax = i = 0

.Louter:
    # %rdx = &L[i*n]
    mov %rax, %rdx
    imul %r8, %rdx
    lea (%r9, %rdx, 8), %rdx

    # dot product length = i+1
    mov %rax, %rdi
    inc %rdi

    vxorpd %ymm0, %ymm0, %ymm0

    # %rsi = number of 8-element groups, %rdi = remainder
    mov %rdi, %rsi
    shr $3, %rsi
    and $7, %rdi

    mov %r10, %rcx         # %rcx points to x[0]

    test %rsi, %rsi
    jz .Lscalar

.Lvec:
    vmovupd (%rdx), %ymm1
    vmovupd (%rcx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $64, %rdx
    add $64, %rcx
    dec %rsi
    jnz .Lvec

.Lscalar:
    test %rdi, %rdi
    jz .Lhsum

.Lsc:
    vmovsd (%rdx), %xmm1
    vmovsd (%rcx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rdx
    add $8, %rcx
    dec %rdi
    jnz .Lsc

.Lhsum:
    # Horizontal sum: reduce 8 doubles in ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [d4, d5, d6, d7]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [d0+d4, d1+d5, d2+d6, d3+d7]
    vpshufd $0x4e, %xmm0, %xmm1     # xmm1 = [d2+d6, d3+d7, d1+d5, d0+d4]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [sum_lo, sum_hi, sum_hi, sum_lo]
    vpshufd $0x55, %xmm0, %xmm1     # xmm1 = [sum_hi, sum_hi, sum_hi, sum_hi]
    vaddsd %xmm1, %xmm0, %xmm0      # xmm0[0] = total sum

    # Store y[i]
    mov %rax, %rdx
    lea (%r11, %rdx, 8), %rdx
    movsd %xmm0, (%rdx)

    inc %rax
    cmp %rax, %r8
    jne .Louter

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
