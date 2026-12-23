# jacobi2d - 2D Jacobi iteration
# Arguments (System V AMD64):
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    movq    %rsp, %rbp
    subq    $8, %rsp          # 16-byte alignment for potential vector ops

    movq    %rdi, %r11        # tsteps
    movq    %rsi, %r10        # n
    movq    %rdx, %rbx        # A
    movq    %rcx, %r12        # B

    # n-1 stored in r9
    leaq    -1(%r10), %r9     # r9 = n - 1 (upper bound, exclusive)
    # 0.2 as a double in a register
    movsd   LC0(%rip), %xmm7  # 0.2

.Ltstep_loop:
    # --- Phase 1: B = 0.2 * (sum of neighbors from A) ---
    movq    $1, %r8           # i = 1
.Lb_outer:
    cmpq    %r9, %r8
    jae     .Lb_done
    # i*n
    imulq   %r10, %r8, %r14   # r14 = i * n
    movq    $1, %r13          # j = 1
.Lb_inner:
    cmpq    %r9, %r13
    jae     .Lb_next_i
    # idx = i*n + j
    leaq    (%r14, %r13), %rax   # rax = i*n + j

    # A[i*n + j]
    movsd   (%rbx, %rax), %xmm0
    # A[i*n + j - 1]
    movsd   -8(%rbx, %rax), %xmm1
    # A[i*n + j + 1]
    movsd   8(%rbx, %rax), %xmm2

    # A[(i+1)*n + j] = A[(i*n + n) + j] = A[rax + n]
    # A[(i-1)*n + j] = A[(i*n - n) + j] = A[rax - n]
    # We need to compute addresses with offset by n bytes? No, n is element count.
    # Element stride is 8 bytes. So offset in bytes is 8*n.
    # Let's precompute 8*n in a register? Or use LEA to compute the byte offset.
    # Actually, we can compute the index for (i+1)*n + j = rax + n
    # and (i-1)*n + j = rax - n
    # Since rax is the element index, the byte offset from base is 8*rax.
    # For (i+1)*n + j, the element index is rax + n.
    # So we can do:
    # movsd (%rbx, %rax, 1) doesn't work with scale.
    # Let's just compute the new indices.
    # Actually, simpler:
    # The address for element k is base + 8*k.
    # We have rax = i*n + j.
    # For (i+1)*n + j: index = rax + n.
    # For (i-1)*n + j: index = rax - n.
    # We can load using the fact that the addresses differ by 8*n bytes.
    # But we can't easily do base + 8*(rax + n) in one instruction without a mul or lea with scale.
    # However, we can do:
    # Let addr = %rbx, %rax  (this is base + rax, which is WRONG. It's base + rax*1? No, movsd takes byte offset or index*scale+disp)
    # Wait, movsd (%rbx, %rax) means memory at address %rbx + %rax. But %rax is an element index, not byte offset!
    # In my previous code, I used `movsd (%rbx, %rax), %xmm0` where %rax = i*n + j.
    # This would only work if %rax was the byte offset. But i*n+j is element index.
    # So `movsd (%rbx, %rax)` is accessing address rbx + rax, which is wrong unless n=1 and j=0?
    # No, the correct addressing is base + 8 * index.
    # So I need to use scale factor 8.
    # movsd (%rbx, %rax, 8) would be correct for the center element.
    # Let me re-check the previous code.
    # Previous: `movsd (%rbx, %rax), %xmm0` where rax = i*n + j.
    # This is definitely wrong. It should be `movsd (%rbx, %rax, 8), %xmm0`.
    # The feedback didn't mention this, but the addressing with scale was the error.
    # So I need to fix ALL memory accesses to use scale 8.

    # Let's rewrite the memory accesses properly.
    # For center: index = rax, byte offset = 8*rax => (%rbx, %rax, 8)
    # For left: index = rax - 1, byte offset = 8*(rax-1) => 8*rax - 8 => -8(%rbx, %rax, 8)
    # For right: index = rax + 1, byte offset = 8*(rax+1) => 8*rax + 8 => 8(%rbx, %rax, 8)
    # For down: index = rax + n, byte offset = 8*(rax+n) => 8*rax + 8*n
    #    Can't easily do this in one instruction unless we precompute 8*n.
    # For up: index = rax - n, byte offset = 8*(rax-n) => 8*rax - 8*n

    # Let's precompute 8*n in a register, say %r15.
    # Then:
    # down: 8*(rax + n) = 8*rax + 8*n => (%rbx, %rax, 8) with disp? No, scale is fixed.
    # We can do: lea 8(%rbx, %rax, 8), %rsi  # No, that gives base + 8*rax + 8.
    # Actually, we can just compute the index and use scale 8.
    # Let's compute indices:
    # idx_center = rax
    # idx_left = rax - 1
    # idx_right = rax + 1
    # idx_down = rax + n
    # idx_up = rax - n
    # Then use movsd (%rbx, %reg_idx, 8) for each.
    # This is 5 movsd instructions, no fancy addressing tricks needed for the n-offsets.

    # Let's do that.

    # Re-compute indices:
    # We already have rax = i*n + j
    # idx_left = rax - 1
    # idx_right = rax + 1
    # idx_down = rax + n
    # idx_up = rax - n

    # Load A values:
    # A[idx_center]
    movsd   (%rbx, %rax, 8), %xmm0
    # A[idx_left]
    leaq    -1(%rax), %r15
    movsd   (%rbx, %r15, 8), %xmm1
    # A[idx_right]
    leaq    1(%rax), %r15
    movsd   (%rbx, %r15, 8), %xmm2
    # A[idx_down]
    leaq    (%rax, %r10), %r15   # r15 = rax + n
    movsd   (%rbx, %r15, 8), %xmm3
    # A[idx_up]
    leaq    (%rax, -%r10), %r15  # r15 = rax - n
    movsd   (%rbx, %r15, 8), %xmm4

    # sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    # multiply by 0.2
    mulsd   %xmm7, %xmm0
    # store to B[idx_center]
    movsd   %xmm0, (%r12, %rax, 8)

    incq    %r13
    jmp     .Lb_inner
.Lb_next_i:
    incq    %r8
    jmp     .Lb_outer
.Lb_done:

    # --- Phase 2: A = 0.2 * (sum of neighbors from B) ---
    movq    $1, %r8           # i = 1
.La_outer:
    cmpq    %r9, %r8
    jae     .La_done
    imulq   %r10, %r8, %r14   # r14 = i * n
    movq    $1, %r13          # j = 1
.La_inner:
    cmpq    %r9, %r13
    jae     .La_next_i
    leaq    (%r14, %r13), %rax   # rax = i*n + j

    # Load B values:
    # B[idx_center]
    movsd   (%r12, %rax, 8), %xmm0
    # B[idx_left]
    leaq    -1(%rax), %r15
    movsd   (%r12, %r15, 8), %xmm1
    # B[idx_right]
    leaq    1(%rax), %r15
    movsd   (%r12, %r15, 8), %xmm2
    # B[idx_down]
    leaq    (%rax, %r10), %r15   # r15 = rax + n
    movsd   (%r12, %r15, 8), %xmm3
    # B[idx_up]
    leaq    (%rax, -%r10), %r15  # r15 = rax - n
    movsd   (%r12, %r15, 8), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%rbx, %rax, 8)

    incq    %r13
    jmp     .La_inner
.La_next_i:
    incq    %r8
    jmp     .La_outer
.La_done:

    # decrement tsteps
    decq    %r11
    testq   %r11, %r11
    jne     .Ltstep_loop

    # epilogue
    addq    $8, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .rodata
    .align 8
LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
