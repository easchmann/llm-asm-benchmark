# spmv.S — CSR sparse matrix times dense vector (y = A * x)
# GNU assembler, AT&T syntax, x86-64 Linux (System V ABI).
# AVX2 for the vector body, SSE2-class scalar ops for the tail.

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    push   %r12                     # r12 = walking col pointer
    push   %r13                     # r13 = walking val pointer
    push   %r14                     # r14 = walking rowptr pointer
    mov    32(%rsp), %r10           # y  (stack arg; 24 bytes pushed + ret)

    # all-ones dword mask for vgatherdpd
    vpcmpeqd %ymm3, %ymm3, %ymm3

    mov    %rdx, %r14               # rowptr
    mov    %rcx, %r12               # col
    mov    %r8,  %r13               # val
    # r9 = x keeps its incoming value

.Lrow_loop:
    mov    (%r14), %rsi             # start = rowptr[i]
    mov    8(%r14), %r11            # end   = rowptr[i+1]
    add    $8, %r14
    sub    %rsi, %r11               # r11 = count = end - start

    vxorpd %ymm0, %ymm0, %ymm0      # vector accumulator
    vxorpd %xmm5, %xmm5, %xmm5      # scalar accumulator

    .p2align 4
.Lvec_loop:
    cmp    $4, %r11
    jl     .Ltail
    # pack low 32 bits of col[k..k+3] into xmm2
    vmovdqu (%r12), %xmm2           # two longs: [a,b]
    vpshufd $0x08, %xmm2, %xmm2     # [a.lo, b.lo, a.lo, b.lo]
    vmovdqu 16(%r12), %xmm6         # next two longs: [c,d]
    vpshufd $0x08, %xmm6, %xmm6     # [c.lo, d.lo, c.lo, d.lo]
    vpunpcklqdq %xmm6, %xmm2, %xmm2 # [a.lo, b.lo, c.lo, d.lo] (dwords)
    # gather x values: dword indices, scale 8 (element index -> double)
    vgatherdpd %ymm3, (%r9,%xmm2,8), %ymm1
    vmovupd (%r13), %ymm4           # val[k..k+3]
    vmulpd  %ymm4, %ymm1, %ymm1     # val * x
    vaddpd  %ymm1, %ymm0, %ymm0
    add    $32, %r12
    add    $32, %r13
    sub    $4, %r11
    jmp    .Lvec_loop

    .p2align 4
.Ltail:
    test   %r11, %r11
    jz     .Lrow_done
    mov    (%r12), %rax             # col[k] — full 64-bit index
    vmovsd (%r13), %xmm1            # val[k]
    vmulsd (%r9,%rax,8), %xmm1, %xmm1   # val[k] * x[col[k]]
    vaddsd %xmm1, %xmm5, %xmm5
    add    $8, %r12
    add    $8, %r13
    dec    %r11
    jnz    .Ltail

.Lrow_done:
    # reduce ymm0 (4 lanes) to xmm0, fold into xmm5
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm1   # broadcast high lane
    vaddsd %xmm1, %xmm0, %xmm0      # total of 4 lanes
    vaddsd %xmm0, %xmm5, %xmm5      # += tail products
    vmovsd %xmm5, (%r10)            # y[i]; empty rows -> exactly 0.0
    add    $8, %r10

    dec    %rdi
    jnz    .Lrow_loop

    vzeroupper
    pop    %r14
    pop    %r13
    pop    %r12
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
