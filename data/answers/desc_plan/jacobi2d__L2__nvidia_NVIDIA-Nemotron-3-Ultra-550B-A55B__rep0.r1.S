.section .rodata
.align 8
.LC_0_2:
    .double 0.2

.section .text
.align 16
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx        # tsteps
    movq    %rsi, %r12        # n
    movq    %rdx, %r13        # A
    movq    %rcx, %r14        # B

    # Compute row_stride = n * 8 (bytes per row)
    movq    %r12, %r15
    shlq    $3, %r15          # %r15 = n * 8

    # Load constant 0.2 into YMM15 (broadcast)
    vmovsd  .LC_0_2(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # Outer loop over tsteps
.outer_loop:
    # Pass 1: src = A (%r13), dst = B (%r14)
    movq    %r13, %rsi        # src
    movq    %r14, %rdi        # dst
    call    .stencil_pass

    # Pass 2: src = B (%r14), dst = A (%r13)
    movq    %r14, %rsi        # src
    movq    %r13, %rdi        # dst
    call    .stencil_pass

    decq    %rbx
    jnz     .outer_loop

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# stencil_pass(src in %rsi, dst in %rdi, n in %r12, row_stride in %r15, 0.2 in %ymm15)
# Clobbers: %rax, %rcx, %rdx, %r8, %r9, %r10, %r11, %rbp, YMM0-YMM5
# Preserves: %rbx, %r12, %r13, %r14, %r15, %rsi, %rdi
.stencil_pass:
    # Row loop: i = 1 to n-2
    movq    $1, %rbp          # i = 1

.row_loop:
    # Check if i <= n-2  <=>  i+2 <= n
    leaq    2(%rbp), %rax
    cmpq    %r12, %rax
    jg      .row_loop_end     # if i+2 > n, exit

    # Compute row pointers for current i
    # src_above = src + (i-1)*row_stride
    movq    %rbp, %rax
    decq    %rax              # i-1
    imulq   %r15, %rax        # (i-1)*row_stride
    addq    %rsi, %rax        # src_above
    movq    %rax, %r8         # save src_above in %r8

    # src_curr = src + i*row_stride
    movq    %rbp, %rax
    imulq   %r15, %rax        # i*row_stride
    addq    %rsi, %rax        # src_curr
    movq    %rax, %r9         # save src_curr in %r9

    # src_below = src + (i+1)*row_stride
    movq    %rbp, %rax
    incq    %rax              # i+1
    imulq   %r15, %rax        # (i+1)*row_stride
    addq    %rsi, %rax        # src_below
    movq    %rax, %r10        # save src_below in %r10

    # dst_curr = dst + i*row_stride
    movq    %rbp, %rax
    imulq   %r15, %rax        # i*row_stride
    addq    %rdi, %rax        # dst_curr
    movq    %rax, %r11        # save dst_curr in %r11

    # Column loop: j = 1 to n-2
    # Vectorized loop: process 4 columns at a time (j, j+1, j+2, j+3)
    # Condition: j+3 <= n-2  <=>  j+5 <= n
    movq    $1, %rcx          # j = 1
    movq    $8, %rdx          # col_offset = j*8 = 8

.vec_col_loop:
    # Check if j+5 <= n
    leaq    5(%rcx), %rax
    cmpq    %r12, %rax
    jg      .vec_col_loop_end # if j+5 > n, exit vector loop

    # Load 5 vectors (256-bit each = 4 doubles)
    # Left neighbor: src_curr[j-1 .. j+2] at offset col_offset-8
    vmovupd -8(%r9, %rdx), %ymm0
    # Center: src_curr[j .. j+3] at offset col_offset
    vmovupd (%r9, %rdx), %ymm1
    # Right neighbor: src_curr[j+1 .. j+4] at offset col_offset+8
    vmovupd 8(%r9, %rdx), %ymm2
    # Above: src_above[j .. j+3] at offset col_offset
    vmovupd (%r8, %rdx), %ymm3
    # Below: src_below[j .. j+3] at offset col_offset
    vmovupd (%r10, %rdx), %ymm4

    # Sum: left + center + right + above + below
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm5, %ymm5

    # Store to dst_curr[j .. j+3]
    vmovupd %ymm5, (%r11, %rdx)

    # Increment j by 4, col_offset by 32
    addq    $4, %rcx
    addq    $32, %rdx
    jmp     .vec_col_loop

.vec_col_loop_end:
    # Scalar remainder loop for remaining columns (j to n-2)
    # Condition: j <= n-2  <=>  j+2 <= n
.scalar_col_loop:
    leaq    2(%rcx), %rax
    cmpq    %r12, %rax
    jg      .scalar_col_loop_end  # if j+2 > n, exit

    # Load scalar values using xmm registers
    # center = src_curr[j]
    vmovsd  (%r9, %rdx), %xmm0
    # left = src_curr[j-1]
    vmovsd  -8(%r9, %rdx), %xmm1
    # right = src_curr[j+1]
    vmovsd  8(%r9, %rdx), %xmm2
    # above = src_above[j]
    vmovsd  (%r8, %rdx), %xmm3
    # below = src_below[j]
    vmovsd  (%r10, %rdx), %xmm4

    # Sum
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    # Multiply by 0.2 (in xmm15)
    vmulsd  %xmm15, %xmm0, %xmm0

    # Store to dst_curr[j]
    vmovsd  %xmm0, (%r11, %rdx)

    # Next column
    incq    %rcx
    addq    $8, %rdx
    jmp     .scalar_col_loop

.scalar_col_loop_end:
    # Next row
    incq    %rbp
    jmp     .row_loop

.row_loop_end:
    ret

.size jacobi2d, .-jacobi2d
