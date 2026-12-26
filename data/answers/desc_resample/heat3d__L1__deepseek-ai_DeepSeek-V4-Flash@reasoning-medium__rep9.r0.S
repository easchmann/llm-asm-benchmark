    .text
    .globl heat3d
    .type heat3d, @function

    .macro DO_PASS src, dst
        // i loop: i = 1 .. n-2
        movq $1, %r10
        .Li\@:
        leaq -1(%r13), %rax          // n-1
        cmpq %rax, %r10
        jge .Li_end\@

        // i_off = i * n2
        movq %r10, %r11
        imulq %r8, %r11               // i_off (elements)

        // j loop: j = 1 .. n-2
        movq $1, %rbx
        .Lj\@:
        leaq -1(%r13), %rax
        cmpq %rax, %rbx
        jge .Lj_end\@

        // row offset (elements) = i_off + j*n
        movq %rbx, %rax
        imulq %r13, %rax              // j*n
        addq %r11, %rax               // row_offset (elements)
        shlq $3, %rax                 // *8 -> bytes
        movq %rax, %r9                // base_offset (bytes)

        // k loop: k = 1 .. n-2
        movq $1, %rcx
        .Lk\@:
        leaq -1(%r13), %rax
        cmpq %rax, %rcx
        jge .Lk_end\@

        // total offset = base_offset + k*8
        movq %rcx, %rax
        shlq $3, %rax                 // k*8
        addq %r9, %rax                // total_offset (bytes)

        // src_ptr = src + total_offset
        movq \src, %rdi
        addq %rax, %rdi
        // dst_ptr = dst + total_offset
        movq \dst, %rsi
        addq %rax, %rsi

        // central value
        vmovsd (%rdi), %xmm0

        // sum of six neighbours
        vxorpd %xmm1, %xmm1, %xmm1

        // k+1
        vmovsd 8(%rdi), %xmm2
        vaddsd %xmm2, %xmm1, %xmm1
        // k-1
        vmovsd -8(%rdi), %xmm2
        vaddsd %xmm2, %xmm1, %xmm1

        // j+1: offset = n_bytes
        movq %r13, %rax
        shlq $3, %rax                 // n_bytes
        vmovsd (%rdi,%rax), %xmm2
        vaddsd %xmm2, %xmm1, %xmm1

        // j-1
        movq %rdi, %rdx
        subq %rax, %rdx
        vmovsd (%rdx), %xmm2
        vaddsd %xmm2, %xmm1, %xmm1

        // i+1: offset = n2_bytes
        movq %r8, %rax
        shlq $3, %rax                 // n2_bytes
        vmovsd (%rdi,%rax), %xmm2
        vaddsd %xmm2, %xmm1, %xmm1

        // i-1
        movq %rdi, %rdx
        subq %rax, %rdx
        vmovsd (%rdx), %xmm2
        vaddsd %xmm2, %xmm1, %xmm1

        // result = 0.25*central + 0.125*sum
        vmovsd .Lconst_quarter(%rip), %xmm3
        vmulsd %xmm0, %xmm3, %xmm0    // 0.25*central
        vmovsd .Lconst_eighth(%rip), %xmm3
        vmulsd %xmm1, %xmm3, %xmm1    // 0.125*sum
        vaddsd %xmm0, %xmm1, %xmm1    // result

        vmovsd %xmm1, (%rsi)          // store to dst

        incq %rcx
        jmp .Lk\@
        .Lk_end\@:

        incq %rbx
        jmp .Lj\@
        .Lj_end\@:

        incq %r10
        jmp .Li\@
        .Li_end\@:
    .endm

heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // save arguments
    movq %rdi, %r12          // tsteps
    movq %rsi, %r13          // n
    movq %rdx, %r14          // A
    movq %rcx, %r15          // B

    // compute n2 = n*n
    movq %r13, %r8
    imulq %r13, %r8          // r8 = n2

    testq %r12, %r12
    jz .Ldone

.Louter:
    // B = f(A)
    DO_PASS %r14, %r15

    // A = f(B)
    DO_PASS %r15, %r14

    decq %r12
    jnz .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 8
.Lconst_quarter:
    .double 0.25
.Lconst_eighth:
    .double 0.125
.size heat3d, .-heat3d
