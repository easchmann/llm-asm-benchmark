.text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    # ---------------------------------------------------------
    # Register mapping (System V AMD64 ABI):
    #   rdi = tsteps
    #   rsi = n
    #   rdx = A
    #   rcx = B
    # ---------------------------------------------------------
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # tsteps
    movq    %rsi, %r14          # n
    movq    %rdx, %r12          # A base
    movq    %rcx, %r13          # B base

    # ---------------------------------------------------------
    # Pre-compute constant values
    # ---------------------------------------------------------
    movl    $0x3fc00000, %eax   # 0.125 as float32 bit-pattern
    vmovd   %eax, %xmm15
    vbroadcastss %xmm15, %ymm15 # ymm15 = 0.125
    vbroadcastss %xmm15, %ymm14 # ymm14 = 0.125  (second copy)
    vxorps  %ymm13, %ymm13, %ymm13  # ymm13 = 0
    vmovdqa %ymm13, %ymm12      # ymm12 = 0  (used for blend)

    # stride = n * n
    imulq   %r14, %r14          # r14 = n^2 (stride)
    # pre-calc 2 * stride and 3 * stride for neighbour addressing
    leaq    (%r14,%r14), %r11   # r11 = 2*stride
    leaq    (%r14,%r11), %r10   # r10 = 3*stride

.L_tstep_loop:
    # ---------------------------------------------------------
    # Ping-pong A <-> B, total of 2 sub-steps per tstep
    # We will use r8 = src, r9 = dst
    # ---------------------------------------------------------
    movq    %r12, %r8           # src = A
    movq    %r13, %r9           # dst = B
    movl    $2, %ecx            # two sub-steps

.L_substep_loop:
    # ---------------------------------------------------------
    # r8 = src base, r9 = dst base
    # ---------------------------------------------------------
    movq    %r14, %rbx          # rbx = stride (n^2)

    # ---- i loop (1 .. n-2) ----
    movq    $1, %rsi            # i = 1
.L_i_loop:
    # j loop (1 .. n-2)
    movq    $1, %rdi            # j = 1
.L_j_loop:
    # k vector loop (1 .. n-2) step 4
    leaq    (%r8,%rsi,8), %rax  # r8 + i*8
    imulq   %rbx, %rax          # (i*8) * stride?  WAIT — careful:
    # Actually element index = (i*n + j)*n + k, stride = n^2.
    # Address = base + ((i*n + j)*n + k)*8
    # We will compute base_i = i*stride*8, base_ij = (i*n + j)*n*8
    # Better: keep running pointers.

    # Compute base pointer for this (i,j) row in src and dst
    movq    %rsi, %rax
    imulq   %r14, %rax          # i * n
    addq    %rdi, %rax          # + j
    imulq   %r14, %rax          # * n
    shlq    $3, %rax            # *8 (sizeof double)
    leaq    (%r8,%rax), %r10    # src row base
    leaq    (%r9,%rax), %r11    # dst row base

    movq    $1, %rdx            # k = 1
.L_k_loop:
    # Load 4 consecutive k values: k, k+1, k+2, k+3
    # src(k-1), src(k), src(k+1), src(k+2), src(k+3), src(k+4)
    # We need centre, left (k-1), right (k+4) for 4-wide centred stencil
    vmovupd (%r10,%rdx,8), %ymm0        # centre  k..k+3
    vmovupd -8(%r10,%rdx,8), %ymm1      # left    k-1..k+2
    vmovupd 32(%r10,%rdx,8), %ymm2      # right   k+4..k+7

    # y-direction (j-1, j+1) stride = n*8
    leaq    (%r10,%r14,8), %rax         # j+1 row
    vmovupd (%rax,%rdx,8), %ymm3        # y+
    vmovupd -8(%rax,%rdx,8), %ymm4      # y+ left
    vmovupd 32(%rax,%rdx,8), %ymm5      # y+ right
    leaq    (-%r14,8), %rax             # -stride*8
    leaq    (%r10,%rax), %rax           # j-1 row
    vmovupd (%rax,%rdx,8), %ymm6        # y-
    vmovupd -8(%rax,%rdx,8), %ymm7      # y- left
    vmovupd 32(%rax,%rdx,8), %ymm8      # y- right

    # z-direction (i-1, i+1) stride = n^2*8 = %rbx*8
    leaq    (%r10,%rbx,8), %rax         # i+1 plane
    vmovupd (%rax,%rdx,8), %ymm9        # z+
    vmovupd -8(%rax,%rdx,8), %ymm10     # z+ left
    vmovupd 32(%rax,%rdx,8), %ymm11     # z+ right
    leaq    (-%rbx,8), %rax             # -stride*8
    leaq    (%r10,%rax), %rax           # i-1 plane
    vmovupd (%rax,%rdx,8), %ymm12       # z-
    vmovupd -8(%rax,%rdx,8), %ymm13     # z- left
    vmovupd 32(%rax,%rdx,8), %ymm14     # z- right

    # ---------------------------------------------------------
    # Compute Laplacian = (left-2*centre+right) for x,y,z
    # ---------------------------------------------------------
    vaddpd  %ymm1, %ymm2, %ymm1         # x neighbours sum
    vaddpd  %ymm3, %ymm6, %ymm3         # y neighbours sum
    vaddpd  %ymm9, %ymm12, %ymm9        # z neighbours sum

    vaddpd  %ymm3, %ymm1, %ymm1         # x+y
    vaddpd  %ymm9, %ymm1, %ymm1         # x+y+z  (sum of 6 neighbours)

    vmulpd  %ymm15, %ymm0, %ymm0        # 0.125 * centre * 2? wait
    # Actually formula: new = centre + 0.125 * (sum6 - 6*centre)
    # = centre + 0.125*sum6 - 0.75*centre
    # = 0.25*centre + 0.125*sum6
    vmulpd  %ymm15, %ymm1, %ymm1        # 0.125 * sum6
    vmulpd  %ymm15, %ymm0, %ymm0        # 0.125 * centre
    vaddpd  %ymm0, %ymm0, %ymm0         # 0.25 * centre
    vaddpd  %ymm1, %ymm0, %ymm0         # result

    vmovupd %ymm0, (%r11,%rdx,8)        # store 4 results

    addq    $4, %rdx                    # k += 4
    cmpq    %r14, %rdx                  # n
    jl      .L_k_loop

    # next j
    incq    %rdi
    cmpq    %r14, %rdi
    jl      .L_j_loop

    # next i
    incq    %rsi
    cmpq    %r14, %rsi
    jl      .L_i_loop

    # swap src/dst for next sub-step
    xchgq   %r8, %r9
    decl    %ecx
    jnz     .L_substep_loop

    # next tstep
    decq    %r15
    jnz     .L_tstep_loop

    # ---------------------------------------------------------
    # Epilogue
    # ---------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
