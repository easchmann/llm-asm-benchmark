.text
.globl atax
.type atax,@function
atax:
    movq %rdx, %r11
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %r10d, %r10d
.Lzero_y4:
    movq %rsi, %rdx
    subq %r10, %rdx
    cmpq $4, %rdx
    jl .Lzero_y1
    vmovupd %ymm0, (%r8,%r10,8)
    addq $4, %r10
    jmp .Lzero_y4
.Lzero_y1:
    cmpq %rsi, %r10
    jge .Ly_zeroed
    vmovsd %xmm0, (%r8,%r10,8)
    incq %r10
    jmp .Lzero_y1
.Ly_zeroed:
    xorl %eax, %eax
.Lrows:
    cmpq %rdi, %rax
    jge .Lret
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm3, %ymm3, %ymm3
    xorl %r10d, %r10d
.Ldot8:
    movq %rsi, %rdx
    subq %r10, %rdx
    cmpq $8, %rdx
    jl .Ldot4
    vmovupd (%r11,%r10,8), %ymm1
    vmovupd (%rcx,%r10,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd 32(%r11,%r10,8), %ymm1
    vmovupd 32(%rcx,%r10,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm3, %ymm3
    addq $8, %r10
    jmp .Ldot8
.Ldot4:
    movq %rsi, %rdx
    subq %r10, %rdx
    cmpq $4, %rdx
    jl .Ldot_sum
    vmovupd (%r11,%r10,8), %ymm1
    vmovupd (%rcx,%r10,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %r10
    jmp .Ldot4
.Ldot_sum:
    vaddpd %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
.Ldot1:
    cmpq %rsi, %r10
    jge .Ldot_done
    vmovsd (%r11,%r10,8), %xmm1
    vmovsd (%rcx,%r10,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r10
    jmp .Ldot1
.Ldot_done:
    vmovsd %xmm0, (%r9,%rax,8)
    vbroadcastsd (%r9,%rax,8), %ymm4
    xorl %r10d, %r10d
.Lupd4:
    movq %rsi, %rdx
    subq %r10, %rdx
    cmpq $4, %rdx
    jl .Lupd1
    vmovupd (%r11,%r10,8), %ymm1
    vmulpd %ymm4, %ymm1, %ymm1
    vmovupd (%r8,%r10,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    addq $4, %r10
    jmp .Lupd4
.Lupd1:
    cmpq %rsi, %r10
    jge .Lnext_row
    vmovsd (%r11,%r10,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r8,%r10,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r8,%r10,8)
    incq %r10
    jmp .Lupd1
.Lnext_row:
    incq %rax
    leaq (%r11,%rsi,8), %r11
    jmp .Lrows
.Lret:
    vzeroupper
    ret
.size atax, .-atax
.section .note.GNU-stack,"",@progbits
