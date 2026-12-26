# double dot(long n, const double *x, const double *y)
# System V AMD64: n = rdi, x = rsi, y = rdx, return in xmm0
# Uses AVX/FMA if available (detected at runtime), otherwise falls back to SSE2.

    .text
    .globl dot
    .type dot, @function

dot:
    push %rbx
    push %r12
    push %r13

    # Keep pointer arguments in callee-saved registers;
    # cpuid clobbers rax, rbx, rcx, rdx.
    mov %rsi, %r12                # x
    mov %rdx, %r13                # y

    # --- Detect AVX + FMA + OSXSAVE ---
    mov $1, %eax
    cpuid
    mov %ecx, %ebx
    and $0x18100000, %ebx         # OSXSAVE(27) | AVX(28) | FMA(12)
    cmp $0x18100000, %ebx
    jne .Lsse2

    # --- Verify OS enables YMM state (XGETBV: XCR0[2:1] == 11b) ---
    xor %ecx, %ecx
    xgetbv
    and $0x6, %eax
    cmp $0x6, %eax
    jne .Lsse2

    # ================= AVX/FMA path =================
    vxorpd %xmm0, %xmm0, %xmm0    # vector accumulator (low 128 of ymm0)
    vxorpd %xmm3, %xmm3, %xmm3    # scalar accumulator for the tail
    mov %rdi, %rcx                # remaining count

.Lavx_loop:
    cmp $4, %rcx
    jb .Lavx_tail
    vmovupd (%r12), %ymm1
    vmovupd (%r13), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0   # ymm0 += ymm1 * ymm2 (4 doubles)
    add $32, %r12
    add $32, %r13
    sub $4, %rcx
    jmp .Lavx_loop

.Lavx_tail:
    test %rcx, %rcx
    je .Lavx_hsum
    vmovsd (%r12), %xmm1
    vmovsd (%r13), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm3   # xmm3 += x[i] * y[i]
    add $8, %r12
    add $8, %r13
    dec %rcx
    jmp .Lavx_tail

.Lavx_hsum:
    # horizontal sum of the 4 lanes in ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0        # pair lanes
    vhaddpd %xmm0, %xmm0, %xmm0       # full horizontal add
    vaddsd %xmm3, %xmm0, %xmm0        # add scalar tail
    vzeroupper
    pop %r13
    pop %r12
    pop %rbx
    ret

    # ================= SSE2 path =================
.Lsse2:
    xorpd %xmm4, %xmm4                # vector accumulator (2 doubles)
    mov %rdi, %rcx

.Lsse_loop:
    cmp $2, %rcx
    jb .Lsse_tail
    movupd (%r12), %xmm1
    movupd (%r13), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm4
    add $16, %r12
    add $16, %r13
    sub $2, %rcx
    jmp .Lsse_loop

.Lsse_tail:
    test %rcx, %rcx
    je .Lsse_hsum
    movsd (%r12), %xmm1
    mulsd (%r13), %xmm1
    addsd %xmm1, %xmm4
    add $8, %r12
    add $8, %r13
    dec %rcx
    jmp .Lsse_tail

.Lsse_hsum:
    # horizontal sum of the 2 lanes in xmm4
    movapd %xmm4, %xmm5
    shufpd $1, %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, %xmm0
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size dot, .-dot
