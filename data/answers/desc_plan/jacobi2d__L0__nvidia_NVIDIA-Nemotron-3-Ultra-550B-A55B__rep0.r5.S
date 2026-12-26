.code64
.section .text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    # Prologue: save callee-saved registers
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Arguments (System V AMD64):
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    # Save A and B in callee-saved registers
    mov     %rdx, %r14          # %r14 = A
    mov     %rcx, %r15          # %r15 = B

    # Compute vec_count = (n-2)/4, rem = (n-2)%4
    mov     %rsi, %rax          # %rax = n
    sub     $2, %rax            # %rax = n-2
    xor     %rdx, %rdx
    mov     $4, %rcx
    div     %rcx                # %rax = vec_count, %rdx = rem
    mov     %rax, %r12          # %r12 = vec_count
    mov     %rdx, %r13          # %r13 = rem

    # stride = n * 8 (bytes per row)
    leaq    0(,%rsi,8), %r8     # %r8 = stride

    # Broadcast 0.2 to YMM5
    vbroadcastsd CONST_0_2(%rip), %ymm5

    # Outer loop over tsteps
    test    %rdi, %rdi
    jz      cleanup
outer_loop:
    # ============================================================
    # Pass 1: B from A
    # src = A (%r14), dst = B (%r15)
    # ============================================================
    mov     %r14, %r9           # %r9 = src base
    mov     %r15, %r10          # %r10 = dst base

    # Initialize row base pointers for i=1
    mov     %r9, %r11           # %r11 = row_up_base = src
    leaq    (%r9,%r8), %rax     # %rax = row_curr_base = src + stride
    leaq    (%r9,%r8,2), %rcx   # %rcx = row_down_base = src + 2*stride
    leaq    (%r10,%r8), %rdx    # %rdx = dst_row_base = dst + stride

    # Compute limit_curr = src + (n-1)*stride
    mov     %rsi, %rbx
    dec     %rbx                # n-1
    imul    %r8, %rbx           # (n-1)*stride
    add     %r9, %rbx           # %rbx = limit_curr

row_loop_1:
    # Column offset starts at 8 bytes (j=1)
    mov     $8, %r10

    # Vector loop (4 doubles per iteration)
    mov     %r12, %r9           # vector counter
    test    %r9, %r9
    jz      scalar_loop_1

vector_loop_1:
    vmovupd (%rax,%r10), %ymm0          # center
    vmovupd -8(%rax,%r10), %ymm1        # left
    vmovupd 8(%rax,%r10), %ymm2         # right
    vmovupd (%r11,%r10), %ymm3          # up
    vmovupd (%rcx,%r10), %ymm4          # down

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0         # *0.2
    vmovupd %ymm0, (%rdx,%r10)          # store

    add     $32, %r10                   # advance offset by 4*8
    dec     %r9
    jnz     vector_loop_1

    # Scalar loop for remainder columns (1..3)
scalar_loop_1:
    mov     %r13, %r9           # scalar counter
    test    %r9, %r9
    jz      end_row_1

scalar_iter_1:
    vmovsd  (%rax,%r10), %xmm0          # center
    vmovsd  -8(%rax,%r10), %xmm1        # left
    vmovsd  8(%rax,%r10), %xmm2         # right
    vmovsd  (%r11,%r10), %xmm3          # up
    vmovsd  (%rcx,%r10), %xmm4          # down

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0         # *0.2 (low 64 bits of YMM5)
    vmovsd  %xmm0, (%rdx,%r10)

    add     $8, %r10
    dec     %r9
    jnz     scalar_iter_1

    # Advance to next row
end_row_1:
    add     %r8, %r11           # row_up_base += stride
    add     %r8, %rax           # row_curr_base += stride
    add     %r8, %rcx           # row_down_base += stride
    add     %r8, %rdx           # dst_row_base += stride
    cmp     %rbx, %rax          # reached limit_curr?
    jne     row_loop_1

    # ============================================================
    # Pass 2: A from B
    # src = B (%r15), dst = A (%r14)
    # ============================================================
    mov     %r15, %r9           # %r9 = src base
    mov     %r14, %r10          # %r10 = dst base

    # Initialize row base pointers for i=1
    mov     %r9, %r11           # %r11 = row_up_base = src
    leaq    (%r9,%r8), %rax     # %rax = row_curr_base = src + stride
    leaq    (%r9,%r8,2), %rcx   # %rcx = row_down_base = src + 2*stride
    leaq    (%r10,%r8), %rdx    # %rdx = dst_row_base = dst + stride

    # Compute limit_curr = src + (n-1)*stride
    mov     %rsi, %rbx
    dec     %rbx                # n-1
    imul    %r8, %rbx           # (n-1)*stride
    add     %r9, %rbx           # %rbx = limit_curr

row_loop_2:
    # Column offset starts at 8 bytes (j=1)
    mov     $8, %r10

    # Vector loop (4 doubles per iteration)
    mov     %r12, %r9           # vector counter
    test    %r9, %r9
    jz      scalar_loop_2

vector_loop_2:
    vmovupd (%rax,%r10), %ymm0          # center
    vmovupd -8(%rax,%r10), %ymm1        # left
    vmovupd 8(%rax,%r10), %ymm2         # right
    vmovupd (%r11,%r10), %ymm3          # up
    vmovupd (%rcx,%r10), %ymm4          # down

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0         # *0.2
    vmovupd %ymm0, (%rdx,%r10)          # store

    add     $32, %r10                   # advance offset by 4*8
    dec     %r9
    jnz     vector_loop_2

    # Scalar loop for remainder columns (1..3)
scalar_loop_2:
    mov     %r13, %r9           # scalar counter
    test    %r9, %r9
    jz      end_row_2

scalar_iter_2:
    vmovsd  (%rax,%r10), %xmm0          # center
    vmovsd  -8(%rax,%r10), %xmm1        # left
    vmovsd  8(%rax,%r10), %xmm2         # right
    vmovsd  (%r11,%r10), %xmm3          # up
    vmovsd  (%rcx,%r10), %xmm4          # down

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0         # *0.2 (low 64 bits of YMM5)
    vmovsd  %xmm0, (%rdx,%r10)

    add     $8, %r10
    dec     %r9
    jnz     scalar_iter_2

    # Advance to next row
end_row_2:
    add     %r8, %r11           # row_up_base += stride
    add     %r8, %rax           # row_curr_base += stride
    add     %r8, %rcx           # row_down_base += stride
    add     %r8, %rdx           # dst_row_base += stride
    cmp     %rbx, %rax          # reached limit_curr?
    jne     row_loop_2

    # Next time step
    dec     %rdi
    jnz     outer_loop

cleanup:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
CONST_0_2:
    .double 0.2

.section .text
.size jacobi2d, .-jacobi2d
