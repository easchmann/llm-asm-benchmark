.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # ------------------------------------------------------------------
    # Product 1: E = A * B
    # p = ni (rdi), r = nk (rdx), q = nj (rsi)
    # X = E (r9), Y = A (56(%rsp)), Z = B (64(%rsp))
    # ------------------------------------------------------------------
    mov 56(%rsp), %r14        # Y = A
    mov 64(%rsp), %r12        # Z = B
    mov %r9, %r13             # X = E
    xor %rbx, %rbx            # i = 0
    mov %rsi, %r10            # q = nj
    and $~3, %r10             # r10 = q & -4
    lea (,%rsi,8), %r11       # r11 = 8*q

.Lloop_i1:
    # Zero row i of X
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
    cmp %r10, %rax
    jge .Lzero_scalar1
.Lzero_vec1:
    vmovupd %ymm0, (%r13,%rax,8)
    add $4, %rax
    cmp %r10, %rax
    jl .Lzero_vec1
.Lzero_scalar1:
    cmp %rsi, %rax
    jge .Lzero_done1
    vmovsd %xmm0, (%r13,%rax,8)
    inc %rax
    cmp %rsi, %rax
    jl .Lzero_scalar1
.Lzero_done1:

    mov %r12, %r15            # r15 = Z base
    xor %rbp, %rbp            # k = 0

.Lloop_k1:
    vbroadcastsd (%r14,%rbp,8), %ymm0   # broadcast Y[i][k]

    xor %rax, %rax
    cmp %r10, %rax
    jge .Lscalar_tail1
.Lvec_loop1:
    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    add $4, %rax
    cmp %r10, %rax
    jl .Lvec_loop1

.Lscalar_tail1:
    cmp %rsi, %rax
    jge .Lk_done1
    vmovsd (%r15,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r13,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)
    inc %rax
    cmp %rsi, %rax
    jl .Lscalar_tail1

.Lk_done1:
    add %r11, %r15            # advance r15 to next row of Z
    inc %rbp
    cmp %rdx, %rbp            # r = nk
    jl .Lloop_k1

    add %r11, %r13            # advance r13 to next row of X
    lea (,%rdx,8), %rax       # 8*r = 8*nk
    add %rax, %r14            # advance r14 to next row of Y
    inc %rbx
    cmp %rdi, %rbx            # p = ni
    jl .Lloop_i1

    # ------------------------------------------------------------------
    # Product 2: F = C * D
    # p = nj (rsi), r = nm (r8), q = nl (rcx)
    # X = F (72(%rsp)), Y = C (80(%rsp)), Z = D (88(%rsp))
    # ------------------------------------------------------------------
    mov 72(%rsp), %r13        # X = F
    mov 80(%rsp), %r14        # Y = C
    mov 88(%rsp), %r12        # Z = D
    xor %rbx, %rbx            # i = 0
    mov %rcx, %r10            # q = nl
    and $~3, %r10
    lea (,%rcx,8), %r11       # r11 = 8*q

.Lloop_i2:
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
    cmp %r10, %rax
    jge .Lzero_scalar2
.Lzero_vec2:
    vmovupd %ymm0, (%r13,%rax,8)
    add $4, %rax
    cmp %r10, %rax
    jl .Lzero_vec2
.Lzero_scalar2:
    cmp %rcx, %rax
    jge .Lzero_done2
    vmovsd %xmm0, (%r13,%rax,8)
    inc %rax
    cmp %rcx, %rax
    jl .Lzero_scalar2
.Lzero_done2:

    mov %r12, %r15
    xor %rbp, %rbp

.Lloop_k2:
    vbroadcastsd (%r14,%rbp,8), %ymm0

    xor %rax, %rax
    cmp %r10, %rax
    jge .Lscalar_tail2
.Lvec_loop2:
    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    add $4, %rax
    cmp %r10, %rax
    jl .Lvec_loop2

.Lscalar_tail2:
    cmp %rcx, %rax
    jge .Lk_done2
    vmovsd (%r15,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r13,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)
    inc %rax
    cmp %rcx, %rax
    jl .Lscalar_tail2

.Lk_done2:
    add %r11, %r15
    inc %rbp
    cmp %r8, %rbp             # r = nm
    jl .Lloop_k2

    add %r11, %r13
    lea (,%r8,8), %rax        # 8*r = 8*nm
    add %rax, %r14
    inc %rbx
    cmp %rsi, %rbx            # p = nj
    jl .Lloop_i2

    # ------------------------------------------------------------------
    # Product 3: G = E * F
    # p = ni (rdi), r = nj (rsi), q = nl (rcx)
    # X = G (96(%rsp)), Y = E (r9), Z = F (72(%rsp))
    # ------------------------------------------------------------------
    mov 96(%rsp), %r13        # X = G
    mov %r9, %r14             # Y = E
    mov 72(%rsp), %r12        # Z = F
    xor %rbx, %rbx
    mov %rcx, %r10
    and $~3, %r10
    lea (,%rcx,8), %r11

.Lloop_i3:
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax
    cmp %r10, %rax
    jge .Lzero_scalar3
.Lzero_vec3:
    vmovupd %ymm0, (%r13,%rax,8)
    add $4, %rax
    cmp %r10, %rax
    jl .Lzero_vec3
.Lzero_scalar3:
    cmp %rcx, %rax
    jge .Lzero_done3
    vmovsd %xmm0, (%r13,%rax,8)
    inc %rax
    cmp %rcx, %rax
    jl .Lzero_scalar3
.Lzero_done3:

    mov %r12, %r15
    xor %rbp, %rbp

.Lloop_k3:
    vbroadcastsd (%r14,%rbp,8), %ymm0

    xor %rax, %rax
    cmp %r10, %rax
    jge .Lscalar_tail3
.Lvec_loop3:
    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    add $4, %rax
    cmp %r10, %rax
    jl .Lvec_loop3

.Lscalar_tail3:
    cmp %rcx, %rax
    jge .Lk_done3
    vmovsd (%r15,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r13,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)
    inc %rax
    cmp %rcx, %rax
    jl .Lscalar_tail3

.Lk_done3:
    add %r11, %r15
    inc %rbp
    cmp %rsi, %rbp            # r = nj
    jl .Lloop_k3

    add %r11, %r13
    lea (,%rsi,8), %rax       # 8*r = 8*nj
    add %rax, %r14
    inc %rbx
    cmp %rdi, %rbx            # p = ni
    jl .Lloop_i3

    # Epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    vzeroupper
    ret

.size mm3, .-mm3
