.text
.globl mm3
.type mm3, @function

.macro matmul
.Louter\@:
    cmpq %r11, %rbx
    jge .Lend_outer\@

    # Zero row of X (r13) for q elements
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rax, %rax
.Lzero_vec\@:
    cmpq %r10, %rax
    jge .Lzero_tail\@
    vmovupd %ymm0, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lzero_vec\@
.Lzero_tail\@:
    cmpq %r9, %rax
    jge .Lzero_done\@
    movq $0, (%r13,%rax,8)
    incq %rax
    jmp .Lzero_tail\@
.Lzero_done\@:

    # Inner loop over k
    movq %r12, %r15
    xorq %rbp, %rbp
.Lkloop\@:
    cmpq %r8, %rbp
    jge .Lkloop_end\@

    vbroadcastsd (%r14,%rbp,8), %ymm0

    xorq %rax, %rax
.Ljvec\@:
    cmpq %r10, %rax
    jge .Ljtail\@

    vmovupd (%r15,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%r13,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq $4, %rax
    jmp .Ljvec\@
.Ljtail\@:
    cmpq %r9, %rax
    jge .Ljtail_end\@

    movsd (%r15,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r13,%rax,8), %xmm1
    movsd %xmm1, (%r13,%rax,8)
    incq %rax
    jmp .Ljtail\@
.Ljtail_end\@:

    addq $1, %rbp
    addq %rdi, %r15
    jmp .Lkloop\@
.Lkloop_end\@:

    addq %rdi, %r13
    addq %rsi, %r14
    addq $1, %rbx
    jmp .Louter\@
.Lend_outer\@:
.endm

mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save input registers that will be overwritten (using red zone)
    movq %rdi, -8(%rsp)    # ni
    movq %rsi, -16(%rsp)   # nj
    movq %r8,  -24(%rsp)   # nm
    movq %r9,  -32(%rsp)   # E

    # -----------------------------------------------------------
    # Product 1: E = A * B
    # p = ni, r = nk, q = nj
    # base_Y = A (56(%rsp)), base_Z = B (64(%rsp)), base_X = E (saved)
    # -----------------------------------------------------------
    movq -8(%rsp), %r11        # p = ni
    movq %rdx, %r8             # r = nk
    movq -16(%rsp), %r9        # q = nj
    movq 56(%rsp), %r14        # base_Y = A
    movq 64(%rsp), %r12        # base_Z = B
    movq -32(%rsp), %r13       # base_X = E

    movq %r9, %r10
    andq $-4, %r10             # q_vector = q & -4
    leaq (,%r9,8), %rdi        # 8*q
    leaq (,%r8,8), %rsi        # 8*r
    xorq %rbx, %rbx            # i = 0

    matmul

    # -----------------------------------------------------------
    # Product 2: F = C * D
    # p = nj, r = nm, q = nl
    # base_Y = C (80(%rsp)), base_Z = D (88(%rsp)), base_X = F (72(%rsp))
    # -----------------------------------------------------------
    movq -16(%rsp), %r11       # p = nj
    movq -24(%rsp), %r8        # r = nm
    movq %rcx, %r9             # q = nl
    movq 80(%rsp), %r14        # base_Y = C
    movq 88(%rsp), %r12        # base_Z = D
    movq 72(%rsp), %r13        # base_X = F

    movq %r9, %r10
    andq $-4, %r10
    leaq (,%r9,8), %rdi
    leaq (,%r8,8), %rsi
    xorq %rbx, %rbx

    matmul

    # -----------------------------------------------------------
    # Product 3: G = E * F
    # p = ni, r = nj, q = nl
    # base_Y = E (saved), base_Z = F (72(%rsp)), base_X = G (96(%rsp))
    # -----------------------------------------------------------
    movq -8(%rsp), %r11        # p = ni
    movq -16(%rsp), %r8        # r = nj
    movq %rcx, %r9             # q = nl
    movq -32(%rsp), %r14       # base_Y = E
    movq 72(%rsp), %r12        # base_Z = F
    movq 96(%rsp), %r13        # base_X = G

    movq %r9, %r10
    andq $-4, %r10
    leaq (,%r9,8), %rdi
    leaq (,%r8,8), %rsi
    xorq %rbx, %rbx

    matmul

    # Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret

.size mm3, .-mm3
