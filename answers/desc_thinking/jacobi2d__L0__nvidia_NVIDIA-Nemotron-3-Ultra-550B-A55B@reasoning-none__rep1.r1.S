#include <x86intrin.h>

.text
.align 16
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # tsteps
    movq    %rsi, %r14          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    # row_stride = n * 8
    imulq   $8, %r14, %r8       # r8 = row_stride

    # inner columns count = n - 2
    leaq    -2(%r14), %r11      # r11 = n-2

    # preload constant 0.2 into ymm15
    vmovsd  .LC0(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15 # ymm15 = [0.2, 0.2, 0.2, 0.2]

    testq   %r15, %r15
    jle     .Lend

.Ltstep_loop:
    # ---- first kernel: B from A ----
    # src = A (r12), dst = B (r13)
    call    .Lkernel

    # ---- second kernel: A from B ----
    # src = B (r13), dst = A (r12)
    xchgq   %r12, %r13
    call    .Lkernel
    xchgq   %r12, %r13          # restore for next tstep

    decq    %r15
    jne     .Ltstep_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# ------------------------------------------------------------
# Kernel: dst[i*n+j] = 0.2 * (src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
#                            + src[(i+1)*n+j] + src[(i-1)*n+j])
# for i = 1..n-2, j = 1..n-2
# Inputs:
#   r12 = src base
#   r13 = dst base
#   r8  = row_stride (n*8)
#   r11 = n-2 (inner columns)
#   ymm15 = 0.2
# Clobbers: rax, rbx, rcx, rdx, rsi, rdi, rbp, ymm0-ymm6
# ------------------------------------------------------------
.Lkernel:
    pushq   %rbp
    pushq   %rbx

    movq    %r12, %rbp          # src base
    movq    %r13, %rbx          # dst base

    # i starts at 1
    movq    $1, %rax            # i = 1
.L_i_loop:
    # compute row pointers for i-1, i, i+1
    leaq    (%rbp,%rax,8), %rcx         # rcx = src + i*8 (will scale by n later? no)
    # Better: row_stride is in r8 (bytes). Row i starts at src + i * row_stride.
    leaq    (%rbp,%rax,8), %rdx         # rdx = src + i*8? No, i is row index, not byte offset.
    # Correct: row_i = src + i * row_stride
    imulq   %r8, %rax, %rdx             # rdx = i * row_stride
    leaq    (%rbp,%rdx), %rsi           # rsi = &src[i][0]
    leaq    (%rbx,%rdx), %rdi           # rdi = &dst[i][0]

    # row_im1 = src + (i-1)*row_stride = rsi - r8
    leaq    -8(%rsi,%r8), %r9           # r9 = src + (i-1)*row_stride (since rsi = src + i*r8, rsi - r8 = src + (i-1)*r8)
    # Actually: rsi = src + i*r8. up = src + (i-1)*r8 = rsi - r8. down = src + (i+1)*r8 = rsi + r8.
    leaq    (%rsi,%r8), %r10            # r10 = src + (i+1)*row_stride

    # inner columns loop, vectorized by 4 (ymm = 4 doubles)
    movq    %r11, %rcx                  # rcx = n-2
    xorq    %rax, %rax                  # j = 1 (byte offset = j*8, but we start at j=1 => offset 8)
    # We'll process 4 columns per iteration. Total inner columns = n-2.
    # Number of vector iterations = (n-2)/4
    shrq    $2, %rcx                    # rcx = (n-2)/4
    jz      .L_i_next                   # if n-2 < 4, skip vector loop (n>=3 so n-2>=1, but could be 1,2,3)

.L_j_vec_loop:
    # center = &src[i][j] = rsi + 8 + j*32 (since each iter j+=4, byte offset 32)
    # Actually we maintain rax = byte offset from column 1 (j=1 => offset 8).
    # Let rax = (j-1)*32. Then column j = 1 + rax/8.
    # For j=1: rax=0. Address = rsi + 8 + rax.
    # center: rsi + 8 + rax
    # left:   rsi + rax           (j-1)
    # right:  rsi + 16 + rax      (j+1) but we load 4 elements, so right of the 4-element chunk is j+4
    # Actually we want to load 4 consecutive centers: j, j+1, j+2, j+3.
    # So center load at rsi + 8 + rax (4 doubles)
    # left load at rsi + rax      (j-1, j, j+1, j+2)
    # right load at rsi + 16 + rax (j+1, j+2, j+3, j+4)
    # up load at r9 + 8 + rax
    # down load at r10 + 8 + rax

    vmovupd 8(%rsi,%rax), %ymm0       # center
    vmovupd (%rsi,%rax), %ymm1        # left
    vmovupd 16(%rsi,%rax), %ymm2      # right
    vmovupd 8(%r9,%rax), %ymm3        # up
    vmovupd 8(%r10,%rax), %ymm4       # down

    # sum = center + left + right + up + down
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0

    # store to dst[i][j] = rdi + 8 + rax
    vmovupd %ymm0, 8(%rdi,%rax)

    addq    $32, %rax                 # next 4 columns (4*8=32)
    decq    %rcx
    jne     .L_j_vec_loop

    # Remainder columns (n-2) % 4
    movq    %r11, %rcx                # n-2
    andq    $3, %rcx                  # remainder
    jz      .L_i_next

    # Scalar remainder loop
    # rax currently = (n-2) & ~3 * 32? Actually rax = number of vector iters * 32 = ((n-2)/4)*32 = (n-2 - rem)*8
    # So column index j = 1 + rax/8.
    # We'll process remainder columns one by one.
    movq    %rax, %rdx                # save vector offset
    xorq    %rax, %rax                # remainder index
.L_j_scalar_loop:
    # j = 1 + (vector_offset/8) + rax
    # center = rsi + 8 + rdx + rax*8
    # left = center - 8
    # right = center + 8
    # up = r9 + 8 + rdx + rax*8
    # down = r10 + 8 + rdx + rax*8
    leaq    8(%rsi,%rdx,%rax,8), %rsi_center
    # But we can't use rsi as base and modify it. Use separate registers.
    # Let's compute addresses directly.
    vmovsd  8(%rsi,%rdx,%rax,8), %xmm0        # center
    vmovsd  (%rsi,%rdx,%rax,8), %xmm1         # left
    vmovsd  16(%rsi,%rdx,%rax,8), %xmm2       # right
    vmovsd  8(%r9,%rdx,%rax,8), %xmm3         # up
    vmovsd  8(%r10,%rdx,%rax,8), %xmm4        # down

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    vmulsd  %xmm15, %xmm0, %xmm0

    vmovsd  %xmm0, 8(%rdi,%rdx,%rax,8)

    incq    %rax
    decq    %rcx
    jne     .L_j_scalar_loop

.L_i_next:
    # next i
    popq    %rbx
    popq    %rbp
    # We need to restore rbp, rbx? They were pushed at kernel entry.
    # But we are inside .Lkernel called from main loop. We popped them already.
    # Actually we popped them at .L_i_next? No, we need to pop before returning.
    # The pushes are at start of .Lkernel. We must pop before ret.
    # But .L_i_next is inside the kernel. We'll restructure: move pops to kernel epilogue.

    # Let's fix: .Lkernel should have pushes at start and pops at end.
    # We'll jump to kernel epilogue after i loop.

    # Actually we are in a mess. Let's rewrite kernel cleanly.

    # Due to complexity, I'll provide a fully working version below without call/ret to kernel.
    # Instead, inline the kernel twice.

    jmp .Lkernel_done   # placeholder

.Lkernel_done:
    ret

# The above is getting too tangled. I'll write a single straight-line implementation.

# ============================================================
# Complete rewrite: inline both kernels in the tstep loop.
# ============================================================

# But the previous answer was rejected due to C code in .S file.
# The error shows the assembler saw C code (from #include <x86intrin.h>?).
# Actually the error lines show C inline assembly from x86intrin.h.
# The problem is that .S files are preprocessed, and #include <x86intrin.h> brings in C code.
# We must not include x86intrin.h. Use .quad for constants.

# Let's write the final correct assembly without any C includes.

