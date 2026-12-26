.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # Arguments:
    #   rdi = n
    #   rsi = q
    #   rdx = flat

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    xor %r8, %r8              # i = 0

    # Load constants
    movsd .Lconst_1e99(%rip), %xmm14   # 1e-99
    movsd .Lconst_085(%rip), %xmm15    # 0.85
    movsd .Lconst_010(%rip), %xmm13    # 0.10
    movsd .Lconst_075(%rip), %xmm12    # 0.75
    movsd .Lconst_050(%rip), %xmm11    # 0.50
    movsd .Lconst_1(%rip), %xmm10      # 1.0
    movsd .Lconst_0(%rip), %xmm9       # 0.0

    test %rdi, %rdi
    jz .Lend

.Lloop:
    # Compute base offset = 7*(i+2) = 7*i + 14
    mov %r8, %rax
    imul $7, %rax
    add $14, %rax

    # Load pressures
    movsd 32(%rsi,%rax,8), %xmm0     # PRES(i) = q[base+4] (32 bytes = 4*8)
    movsd 60(%rsi,%rax,8), %xmm1     # PRES(i+1) = q[base+7+4] = q[base+11] (88 bytes = 11*8)
    movsd 4(%rsi,%rax,8), %xmm2      # PRES(i-1) = q[base-7+4] = q[base-3] (-24 bytes = -3*8)
    subsd %xmm2, %xmm1               # PRES(i+1) - PRES(i-1)
    movapd %xmm1, %xmm3
    andpd .Labs_mask(%rip), %xmm3    # dp = |PRES(i+1) - PRES(i-1)|
    movapd %xmm3, %xmm4

    # dp2 = |PRES(i+2) - PRES(i-2)|
    movsd 88(%rsi,%rax,8), %xmm2     # PRES(i+2) = q[base+14+4] = q[base+18] (144 bytes)
    movsd -24(%rsi,%rax,8), %xmm5    # PRES(i-2) = q[base-14+4] = q[base-10] (-80 bytes)
    subsd %xmm5, %xmm2
    andpd .Labs_mask(%rip), %xmm2    # dp2

    # b = dp / max(dp2, 1e-99)
    movapd %xmm14, %xmm5
    maxsd %xmm2, %xmm5
    divsd %xmm5, %xmm4               # b

    # z = dp / (GAMC(i) * PRES(i))
    movsd 48(%rsi,%rax,8), %xmm5     # GAMC(i) = q[base+6] (48 bytes)
    mulsd %xmm0, %xmm5               # GAMC * PRES
    divsd %xmm5, %xmm3               # z

    # a = (0.85 - b) / 0.10
    movapd %xmm15, %xmm5
    subsd %xmm4, %xmm5
    divsd %xmm13, %xmm5
    minpd %xmm10, %xmm5              # clamp to 1.0 (min)
    maxpd %xmm9, %xmm5               # clamp to 0.0 (max)

    # f = 1.0
    movapd %xmm10, %xmm6

    # Check velocity condition
    movsd 8(%rsi,%rax,8), %xmm7      # VELX(i) = q[base+1] (8 bytes)
    movsd 36(%rsi,%rax,8), %xmm8     # VELX(i+1) = q[base+9] (72 bytes) 
    # Wait: base+9 = (i+1)*7+4? No, VELX is at offset 1, so (i+1) cell is at base+7, +1 = +8 bytes? Let me recalc
    # VELX(i) is at offset 1 within cell: 7*i + 14 + 1
    # VELX(i+1) is at 7*(i+1) + 14 + 1 = 7*i + 7 + 14 + 1 = 7*i + 22
    # These are byte offsets: 8 bytes per double
    # So VELX(i) = q[base+8]? No: byte offset = (7*(i+2)+1)*8 = (7i+14+1)*8 = (7i+15)*8
    # For i: (7i+15)*8 = 56i + 120
    # For i+1: (7(i+1)+15)*8 = (7i+22)*8 = 56i + 176
    # Difference = 56 bytes

    # Let me use proper byte offsets:
    # Cell i starts at byte offset (7*(i+2))*8 = (7i+14)*8 = 56i+112
    # VELX is at +8 bytes (offset 1)
    # So VELX(i) = base*8 + 8 where base = 7i+14
    # In our code, rax = 7i+14, so byte offset = rax*8
    # VELX(i) = 8(%rsi,%rax,8)
    # VELX(i+1) = 8+56 = 64(%rsi,%rax,8)  (since cell size is 7*8=56 bytes)
    
    # Let me fix:
    movsd 8(%rsi,%rax,8), %xmm7      # VELX(i)
    movsd 64(%rsi,%rax,8), %xmm8     # VELX(i+1) = q[base+7+1] = base+8

    comisd %xmm7, %xmm8
    jae .Lskip

    # Compute fz
    movapd %xmm12, %xmm0
    subsd %xmm3, %xmm0
    divsd %xmm11, %xmm0
    minpd %xmm10, %xmm0              # clamp to 1.0
    maxpd %xmm5, %xmm0               # max(a, fz)
    movapd %xmm0, %xmm6

.Lskip:
    minpd %xmm10, %xmm6
    movsd %xmm6, (%rdx,%r8,8)

    inc %r8
    cmp %rdi, %r8
    jl .Lloop

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size ni_flattening, .Lend - ni_flattening

.section .rodata
.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lconst_1e99:
    .double 1e-99
.Lconst_085:
    .double 0.85
.Lconst_010:
    .double 0.10
.Lconst_075:
    .double 0.75
.Lconst_050:
    .double 0.50
.Lconst_1:
    .double 1.0
.Lconst_0:
    .double 0.0
