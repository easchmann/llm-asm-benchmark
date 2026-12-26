    .section .rodata
    .align 8
.Lconst_02:
    .quad 0x3FC999999999999A    # double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
    .p2align 4

jacobi2d:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12           # r12 = tsteps
    mov    %rsi, %r13           # r13 = n
    mov    %rdx, %r14           # r14 = A
    mov    %rcx, %r15           # r15 = B

    # row stride in bytes = n * 8
    mov    %r13, %rbx
    shl    $3, %rbx

    # broadcast 0.2 into all four YMM lanes
    vbroadcastsd .Lconst_02(%rip), %ymm15

.Ltsteps:
    # ---- pass 1: B = 0.2 * (A + neighbours) ----
    mov    %r14, %rax           # src = A
    mov    %r15, %r8            # dst = B
    call   .Ldo_pass

    # ---- pass 2: A = 0.2 * (B + neighbours) ----
    mov    %r15, %rax           # src = B
    mov    %r14, %r8            # dst = A
    call   .Ldo_pass

    dec    %r12
    jnz    .Ltsteps

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

# ============================================================
# .Ldo_pass  –  one Jacobi sweep  (src → dst)
#   on entry:
#     rax   = base of source matrix
#     r8    = base of destination matrix
#     rbx   = row stride in bytes (n*8)
#     r13   = n
#     ymm15 = 0.2 broadcast
#
#   dst[i][j] = 0.2*(src[i][j] + src[i-1][j] + src[i+1][j]
#                        + src[i][j-1] + src[i][j+1])
#   for  i = 1 .. n-2,  j = 1 .. n-2
# ============================================================
.Ldo_pass:
    # set up row pointers for i = 1
    mov    %rax, %r9             # r9  = src row 0  (above)
    lea    (%rax,%rbx), %r10     # r10 = src row 1  (current)
    lea    (%rax,%rbx,2), %r11   # r11 = src row 2  (below)
    lea    (%r8,%rbx), %rcx      # rcx = dst row 1

    # row loop: n-2 iterations
    lea    -2(%r13), %rsi        # rsi = n - 2

.Lrow_loop:
    # number of interior columns
    lea    -2(%r13), %rdi        # rdi = n - 2

    # split into 4-wide vector groups + scalar tail
    mov    %rdi, %rdx
    shr    $2, %rdx              # rdx = (n-2) / 4  (vec groups)
    and    $3, %rdi              # rdi = (n-2) % 4  (tail count)

    # column byte offset starts at 8 (column 1)
    mov    $8, %rax

    # ---- AVX2 main loop (4 doubles per iteration) ----
.Lvec_loop:
    vmovupd  (%r10,%rax), %ymm0       # centre
    vmovupd  (%r9,%rax),  %ymm1       # up
    vmovupd  (%r11,%rax), %ymm2       # down
    vmovupd  -8(%r10,%rax), %ymm3     # left
    vmovupd  8(%r10,%rax),  %ymm4     # right

    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vaddpd   %ymm3, %ymm0, %ymm0
    vaddpd   %ymm4, %ymm0, %ymm0
    vmulpd   %ymm15, %ymm0, %ymm0
    vmovupd  %ymm0, (%rcx,%rax)

    add    $32, %rax
    dec    %rdx
    jnz    .Lvec_loop

    # ---- scalar tail (VEX-encoded to avoid partial-register penalty) ----
.Ltail_loop:
    vmovsd   (%r10,%rax), %xmm0
    vaddsd   (%r9,%rax),  %xmm0, %xmm0
    vaddsd   (%r11,%rax), %xmm0, %xmm0
    vaddsd   -8(%r10,%rax), %xmm0, %xmm0
    vaddsd   8(%r10,%rax),  %xmm0, %xmm0
    vmulsd   %xmm15, %xmm0, %xmm0
    vmovsd   %xmm0, (%rcx,%rax)

    add    $8, %rax
    dec    %rdi
    jnz    .Ltail_loop

    # advance row pointers
    add    %rbx, %r9
    add    %rbx, %r10
    add    %rbx, %r11
    add    %rbx, %rcx

    dec    %rsi
    jnz    .Lrow_loop

    ret

    .size jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
