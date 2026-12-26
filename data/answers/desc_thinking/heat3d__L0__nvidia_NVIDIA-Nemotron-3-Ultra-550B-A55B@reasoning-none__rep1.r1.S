.section .rodata
.align 32
# 0.125 = 1/8
c125: .double 0.125, 0.125, 0.125, 0.125
# -2.0
c_m2: .double -2.0, -2.0, -2.0, -2.0

.text
.align 16
.globl heat3d
.type heat3d, @function
heat3d:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument register mapping (System V AMD64 ABI)
    # RDI = tsteps
    # RSI = n
    # RDX = A
    # RCX = B
    # ------------------------------------------------------------
    movq    %rdi, %rbx          # tsteps
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A
    movq    %rcx, %r14          # B

    # ------------------------------------------------------------
    # Pre-compute constants: n, n*n, n*n*n
    # ------------------------------------------------------------
    movq    %r12, %r15          # r15 = n
    imulq   %r15, %r15          # r15 = n*n  (n2)
    movq    %r15, %r8           # r8  = n2
    imulq   %r12, %r15          # r15 = n*n*n (n3)   not used directly but keep if needed

    # ------------------------------------------------------------
    # Broadcast constants to YMM registers
    # ------------------------------------------------------------
    vbroadcastsd c125(%rip), %ymm14   # ymm14 = 0.125
    vbroadcastsd c_m2(%rip),  %ymm15   # ymm15 = -2.0

.L_tsteps_loop:
    testq   %rbx, %rbx
    jle     .L_end_tsteps

    # --------------------------------------------------------
    # First kernel:  B = update(A)
    # --------------------------------------------------------
    movq    %r13, %rdi          # src = A
    movq    %r14, %rsi          # dst = B
    call    .L_kernel

    # --------------------------------------------------------
    # Second kernel: A = update(B)
    # --------------------------------------------------------
    movq    %r14, %rdi          # src = B
    movq    %r13, %rsi          # dst = A
    call    .L_kernel

    decq    %rbx
    jmp     .L_tsteps_loop

.L_end_tsteps:
    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# ============================================================
# .L_kernel
#   RDI = src (double*)
#   RSI = dst (double*)
#   R12 = n
#   R8  = n2 = n*n
#   YMM14 = 0.125
#   YMM15 = -2.0
# ============================================================
.align 16
.L_kernel:
    pushq   %rbp
    movq    %rsp, %rbp

    # Save extra callee-saved we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13          # src
    movq    %rsi, %r14          # dst
    # r12 = n, r8 = n2 already

    # --------------------------------------------------------
    # Loop order: i (outer), j (middle), k (inner, vectorised)
    # --------------------------------------------------------
    xorq    %rax, %rax          # i = 0
.L_i_loop:
    incq    %rax
    cmpq    %r12, %rax
    jge     .L_i_end
    cmpq    $1, %rax
    jl      .L_i_loop           # skip i=0
    leaq    -1(%r12), %rcx
    cmpq    %rcx, %rax
    jge     .L_i_loop           # skip i=n-1

    # Pre-compute base_i = i * n2
    movq    %rax, %rbx
    imulq   %r8, %rbx           # rbx = i * n2

    xorq    %rdx, %rdx          # j = 0
.L_j_loop:
    incq    %rdx
    cmpq    %r12, %rdx
    jge     .L_j_end
    cmpq    $1, %rdx
    jl      .L_j_loop
    leaq    -1(%r12), %rcx
    cmpq    %rcx, %rdx
    jge     .L_j_loop

    # base_ij = (i*n + j) * n = i*n2 + j*n
    movq    %rbx, %rcx
    movq    %rdx, %r9
    imulq   %r12, %r9           # r9 = j*n
    addq    %r9, %rcx           # rcx = base_ij

    # Vectorised k loop: process 4 doubles per iteration
    movq    $1, %r9             # k = 1
    leaq    -4(%r12), %r10      # limit = n-4 (inclusive start for vector)
.L_k_vec_loop:
    cmpq    %r10, %r9
    jg      .L_k_scalar_pre

    # Offsets (in elements) from base_ij
    # center  = base_ij + k
    # kp1     = base_ij + k + 1
    # km1     = base_ij + k - 1
    # jp1     = base_ij + k + n
    # jm1     = base_ij + k - n
    # ip1     = base_ij + k + n2
    # im1     = base_ij + k - n2

    leaq    (%rcx,%r9,8), %r11          # addr_center = src + (base_ij + k)*8
    addq    %r13, %r11

    # Load 7 stencils
    vmovupd (%r11), %ymm0               # center
    vmovupd 8(%r11), %ymm1              # kp1
    vmovupd -8(%r11), %ymm2             # km1

    leaq    (%r11,%r12,8), %r11         # +n
    vmovupd (%r11), %ymm3               # jp1

    leaq    -16(%r11,%r12,8), %r11      # -n (from +n) => center - n
    vmovupd (%r11), %ymm4               # jm1

    leaq    (%r11,%r8,8), %r11          # +n2
    vmovupd (%r11), %ymm5               # ip1

    leaq    -16(%r11,%r8,8), %r11       # -n2
    vmovupd (%r11), %ymm6               # im1

    # Compute x-dir: kp1 - 2*center + km1
    vmulpd  %ymm14, %ymm0, %ymm7        # 0.125*center
    vfmadd231pd %ymm15, %ymm0, %ymm1    # ymm1 = kp1 + (-2)*center
    vaddpd  %ymm2, %ymm1, %ymm1         # + km1
    vmulpd  %ymm14, %ymm1, %ymm1        # *0.125

    # y-dir: jp1 - 2*center + jm1
    vfmadd231pd %ymm15, %ymm0, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3

    # z-dir: ip1 - 2*center + im1
    vfmadd231pd %ymm15, %ymm0, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmulpd  %ymm14, %ymm5, %ymm5

    # Sum three directions + center
    vaddpd  %ymm1, %ymm3, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm7, %ymm1, %ymm1         # result in ymm1

    # Store to dst
    leaq    (%rcx,%r9,8), %r11
    addq    %r14, %r11
    vmovupd %ymm1, (%r11)

    addq    $4, %r9
    jmp     .L_k_vec_loop

.L_k_scalar_pre:
    # Remainder scalar loop for k = r9 .. n-2
    cmpq    %r12, %r9
    jge     .L_j_loop
    leaq    -1(%r12), %r10
    cmpq    %r10, %r9
    jge     .L_j_loop

.L_k_scalar_loop:
    # Scalar version of stencil
    movq    %rcx, %r11
    addq    %r9, %r11                   # base_ij + k
    salq    $3, %r11                    # *8

    # center
    movsd   (%r13,%r11), %xmm0
    # kp1
    movsd   8(%r13,%r11), %xmm1
    # km1
    movsd   -8(%r13,%r11), %xmm2
    # jp1
    leaq    (%r11,%r12,8), %rax
    movsd   (%r13,%rax), %xmm3
    # jm1
    leaq    -8(%r11,%r12,8), %rax
    movsd   (%r13,%rax), %xmm4
    # ip1
    leaq    (%r11,%r8,8), %rax
    movsd   (%r13,%rax), %xmm5
    # im1
    leaq    -8(%r11,%r8,8), %rax
    movsd   (%r13,%rax), %xmm6

    mulsd   .Lc125(%rip), %xmm0         # 0.125*center
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1                # kp1 - 2*center
    addsd   %xmm2, %xmm1                # + km1
    mulsd   .Lc125(%rip), %xmm1

    subsd   %xmm0, %xmm3
    subsd   %xmm0, %xmm3
    addsd   %xmm4, %xmm3
    mulsd   .Lc125(%rip), %xmm3

    subsd   %xmm0, %xmm5
    subsd   %xmm0, %xmm5
    addsd   %xmm6, %xmm5
    mulsd   .Lc125(%rip), %xmm5

    addsd   %xmm1, %xmm3
    addsd   %xmm5, %xmm3
    addsd   %xmm0, %xmm3

    movsd   %xmm3, (%r14,%r11)

    incq    %r9
    cmpq    %r12, %r9
    jl      .L_k_scalar_loop
    jmp     .L_j_loop

.L_j_end:
    jmp     .L_i_loop

.L_i_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.Lc125: .double 0.125

.size heat3d, .-heat3d

