    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy arguments to callee-saved registers
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Compute constants
    leaq    -2(%r13), %rbp      # n-2 (interior count)
    imulq   $8, %r13, %rbx      # n_bytes = n * 8
    movq    %r13, %rax
    imulq   %r13, %rax          # n^2
    shlq    $3, %rax            # n2_bytes = n^2 * 8
    movq    %rax, %r10          # keep n2_bytes in r10

    # Constant 0.125
    movsd   .LC0(%rip), %xmm7
    vbroadcastsd %xmm7, %ymm7   # ymm7 = 0.125

    # Outer loop over tsteps
.Ltstep_loop:
    # Phase 1: B = A + 0.125*(D_i A + D_j A + D_k A)
    movq    %r14, %rsi          # src = A
    movq    %r15, %rdi          # dst = B
    call    .Lcompute_phase

    # Phase 2: A = B + 0.125*(D_i B + D_j B + D_k B)
    movq    %r15, %rsi          # src = B
    movq    %r14, %rdi          # dst = A
    call    .Lcompute_phase

    decq    %r12
    jnz     .Ltstep_loop

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# Internal subroutine – computes one phase of the stencil update.
# Inputs:
#   %rsi = source array pointer
#   %rdi = destination array pointer
#   %r13 = n
#   %rbp = n-2
#   %rbx = n*8
#   %r10 = n^2*8
#   %ymm7 = 0.125
# Clobbers: %rax, %rcx, %rdx, %r8, %r9, %r11, and ymm0-ymm6
.Lcompute_phase:
    # i loop: for i = 1 to n-2
    movq    $1, %rax

.Li_loop:
    cmp     %rbp, %rax
    jg      .Ldone_phase

    # Compute i*n2_bytes into %rdx
    imulq   %r10, %rax, %rdx

    # j loop: for j = 1 to n-2
    movq    $1, %rcx

.Lj_loop:
    cmp     %rbp, %rcx
    jg      .Lnext_i

    # Compute offsets:
    #   row_ptr = i*n2 + j*n   (in %rdx)
    #   row_jm1 = row_ptr - n
    #   row_jp1 = row_ptr + n
    #   row_im1 = row_ptr - n2
    #   row_ip1 = row_ptr + n2
    movq    %rbx, %r11
    imulq   %rcx, %r11          # j*n
    addq    %r11, %rdx          # row_ptr offset

    # vector_end = 1 + ((n-3)/4)*4   (last vector start k)
    movq    %rbp, %r9
    subq    $1, %r9             # n-3
    shrq    $2, %r9             # (n-3)/4
    shlq    $2, %r9             # *4
    addq    $1, %r9             # vector_end

    # k vector loop: k = 1, 5, 9, ... up to vector_end
    movq    $1, %r8

.Lk_vector:
    cmp     %r9, %r8
    jg      .Lk_scalar

    # Load all 7 vectors.
    # Center row address: src + row_ptr + k*8
    movq    %rsi, %rax
    addq    %rdx, %rax
    leaq    (%rax,%r8,8), %rax

    vmovupd (%rax), %ymm0        # center
    vmovupd -8(%rax), %ymm1      # k-1
    vmovupd 8(%rax), %ymm2       # k+1

    # j-1 row: src + row_ptr - n + k*8
    movq    %rsi, %rcx
    addq    %rdx, %rcx
    subq    %rbx, %rcx
    leaq    (%rcx,%r8,8), %rcx
    vmovupd (%rcx), %ymm3

    # j+1 row: src + row_ptr + n + k*8
    movq    %rsi, %rcx
    addq    %rdx, %rcx
    addq    %rbx, %rcx
    leaq    (%rcx,%r8,8), %rcx
    vmovupd (%rcx), %ymm4

    # i-1 row: src + row_ptr - n2 + k*8
    movq    %rsi, %rcx
    addq    %rdx, %rcx
    subq    %r10, %rcx
    leaq    (%rcx,%r8,8), %rcx
    vmovupd (%rcx), %ymm5

    # i+1 row: src + row_ptr + n2 + k*8
    movq    %rsi, %rcx
    addq    %rdx, %rcx
    addq    %r10, %rcx
    leaq    (%rcx,%r8,8), %rcx
    vmovupd (%rcx), %ymm6

    # Compute delta = (k-1 + k+1 - 2*center) + (j-1 + j+1 - 2*center) + (i-1 + i+1 - 2*center)
    vaddpd  %ymm1, %ymm2, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1

    vaddpd  %ymm3, %ymm4, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3

    vaddpd  %ymm5, %ymm6, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5

    vaddpd  %ymm1, %ymm3, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    vmulpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    # Store to destination
    movq    %rdi, %rcx
    addq    %rdx, %rcx
    leaq    (%rcx,%r8,8), %rcx
    vmovupd %ymm0, (%rcx)

    addq    $4, %r8
    jmp     .Lk_vector

.Lk_scalar:
    # k = vector_end + 1
    movq    %r9, %r8
    incq    %r8

.Lk_scalar_loop:
    cmp     %rbp, %r8
    jg      .Lnext_j

    # Scalar loads
    movq    %rsi, %rax
    addq    %rdx, %rax
    leaq    (%rax,%r8,8), %rax
    movsd   (%rax), %xmm0        # center
    movsd   -8(%rax), %xmm1      # k-1
    movsd   8(%rax), %xmm2       # k+1

    movq    %rsi, %rcx
    addq    %rdx, %rcx
    subq    %rbx, %rcx
    leaq    (%rcx,%r8,8), %rcx
    movsd   (%rcx), %xmm3        # j-1

    movq    %rsi, %rcx
    addq    %rdx, %rcx
    addq    %rbx, %rcx
    leaq    (%rcx,%r8,8), %rcx
    movsd   (%rcx), %xmm4        # j+1

    movq    %rsi, %rcx
    addq    %rdx, %rcx
    subq    %r10, %rcx
    leaq    (%rcx,%r8,8), %rcx
    movsd   (%rcx), %xmm5        # i-1

    movq    %rsi, %rcx
    addq    %rdx, %rcx
    addq    %r10, %rcx
    leaq    (%rcx,%r8,8), %rcx
    movsd   (%rcx), %xmm6        # i+1

    # Scalar compute
    addsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2         # k-delta

    addsd   %xmm3, %xmm4
    subsd   %xmm0, %xmm4
    subsd   %xmm0, %xmm4         # j-delta

    addsd   %xmm5, %xmm6
    subsd   %xmm0, %xmm6
    subsd   %xmm0, %xmm6         # i-delta

    addsd   %xmm2, %xmm4
    addsd   %xmm6, %xmm4
    mulsd   %xmm7, %xmm4
    addsd   %xmm0, %xmm4

    movq    %rdi, %rcx
    addq    %rdx, %rcx
    leaq    (%rcx,%r8,8), %rcx
    movsd   %xmm4, (%rcx)

    incq    %r8
    jmp     .Lk_scalar_loop

.Lnext_j:
    incq    %rcx
    jmp     .Lj_loop

.Lnext_i:
    incq    %rax
    jmp     .Li_loop

.Ldone_phase:
    ret

    .section .rodata
.LC0:
    .double 0.125

    .text
.Lend_heat3d:
    .size heat3d, .Lend_heat3d - heat3d
