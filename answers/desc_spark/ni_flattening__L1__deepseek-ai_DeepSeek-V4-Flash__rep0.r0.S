    .text
    .globl ni_flattening
    .type ni_flattening, @function

// void ni_flattening(long n, const double *q, double *flat)
// rdi = n, rsi = q, rdx = flat

ni_flattening:
    // Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          // keep stack aligned

    // rdi = n
    // rsi = q
    // rdx = flat

    // rbx = loop index i
    xorl %ebx, %ebx        // i = 0

    // For constants:
    // 0.85, 0.10, 0.75, 0.50, 1e-99
    // We'll place into xmm14, xmm15
    movsd .Lconst_085(%rip), %xmm14   // 0.85
    movsd .Lconst_010(%rip), %xmm15   // 0.10

    // Also preload 0.75, 0.50, 1e-99 into regs later.

    // Main loop
.Lloop:
    cmpq %rbx, %rdi
    jle .Lend

    // Compute pointers:
    // q cell i = q + 7*(i+2)
    // q cell i-1 = q + 7*(i+1)
    // q cell i+1 = q + 7*(i+3)
    // q cell i-2 = q + 7*i
    // q cell i+2 = q + 7*(i+4)

    // Let's compute offsets:
    // base offset for cell i: 7*(i+2) = 7i + 14
    // We'll use rax = i, rcx = 7i

    movq %rbx, %rax
    imulq $7, %rax, %rcx      // rcx = 7i

    // Pointer to cell i-2: q + 7i
    leaq (%rsi,%rcx,8), %r8
    // Pointer to cell i-1: q + 7(i+1) = r8 + 7*8 = r8 + 56
    leaq 56(%r8), %r9
    // Pointer to cell i: r8 + 112
    leaq 112(%r8), %r10
    // Pointer to cell i+1: r8 + 168
    leaq 168(%r8), %r11
    // Pointer to cell i+2: r8 + 224
    leaq 224(%r8), %r12

    // Load pressure: offset 4 (0-based) in cell
    // p[i+1] = [r11 + 4*8]
    // p[i-1] = [r9  + 4*8]
    // p[i+2] = [r12 + 4*8]
    // p[i-2] = [r8  + 4*8]
    // p[i]   = [r10 + 4*8]

    movsd 32(%r11), %xmm0    // p[i+1]
    movsd 32(%r9),  %xmm1    // p[i-1]
    movsd 32(%r12), %xmm2    // p[i+2]
    movsd 32(%r8),  %xmm3    // p[i-2]
    movsd 32(%r10), %xmm4    // p[i]

    // d1 = |p[i+1] - p[i-1]|
    subsd %xmm1, %xmm0
    andpd .Labs_mask(%rip), %xmm0   // abs
    // xmm0 = d1

    // d2 = |p[i+2] - p[i-2]|
    subsd %xmm3, %xmm2
    andpd .Labs_mask(%rip), %xmm2   // abs
    // xmm2 = d2

    // b = d1 / max(d2, 1e-99)
    movsd .Lconst_1em99(%rip), %xmm5
    maxsd %xmm2, %xmm5       // max(d2, 1e-99)
    movsd %xmm0, %xmm6
    divsd %xmm5, %xmm6       // xmm6 = b

    // z = d1 / (gamma[i] * p[i])
    // gamma[i] is at offset 5 in cell
    movsd 40(%r10), %xmm7    // gamma[i]
    mulsd %xmm4, %xmm7       // gamma*p
    movsd %xmm0, %xmm8
    divsd %xmm7, %xmm8       // xmm8 = z

    // a = max(0, min(1, (0.85 - b) / 0.10))
    movsd %xmm6, %xmm9       // b
    movsd %xmm14, %xmm10     // 0.85
    subsd %xmm9, %xmm10      // 0.85 - b
    divsd %xmm15, %xmm10     // /0.10
    // clamp: min(1, x), then max(0, result)
    movsd .Lconst_1(%rip), %xmm11
    minsd %xmm11, %xmm10
    xorpd %xmm12, %xmm12     // 0.0
    maxsd %xmm12, %xmm10     // xmm10 = a

    // f = 1
    movsd %xmm11, %xmm13     // f = 1.0

    // if u[i+1] < u[i]
    // u is offset 1 (x-velocity)
    movsd 8(%r11), %xmm0     // u[i+1]
    movsd 8(%r10), %xmm1     // u[i]
    ucomisd %xmm1, %xmm0
    jae .Lskip_update

    // f = max(a, min(1, (0.75 - z)/0.50))
    movsd .Lconst_075(%rip), %xmm2   // 0.75
    subsd %xmm8, %xmm2       // 0.75 - z
    movsd .Lconst_050(%rip), %xmm3   // 0.50
    divsd %xmm3, %xmm2       // (0.75-z)/0.5
    minsd %xmm11, %xmm2      // min(1, x)
    maxsd %xmm10, %xmm2      // max(a, x)
    movsd %xmm2, %xmm13      // f = result

.Lskip_update:
    // flat[i] = min(1, f)
    minsd %xmm11, %xmm13
    movsd %xmm13, (%rdx,%rbx,8)

    // increment i
    incq %rbx
    jmp .Lloop

.Lend:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
.align 8
.Lconst_085:    .double 0.85
.Lconst_010:    .double 0.10
.Lconst_075:    .double 0.75
.Lconst_050:    .double 0.50
.Lconst_1em99:  .double 1e-99
.Lconst_1:      .double 1.0
.Labs_mask:     .quad 0x7fffffffffffffff
    .text
