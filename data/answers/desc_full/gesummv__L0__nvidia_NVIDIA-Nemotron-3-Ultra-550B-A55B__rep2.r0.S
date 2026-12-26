.section .text
.align 16
.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12

    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    movq    %rdi, %r10            # r10 = n
    movq    %rsi, %r11            # r11 = A_row_ptr (starts at A)
    movq    %rdx, %r12            # r12 = B_base
    subq    %rsi, %r12            # r12 = B_base - A_base
    leaq    (%r10,%r10,0), %rdx   # rdx = n*2? wait, we need n*8. Let's do leaq (,%r10,8), %rdx
    leaq    (,%r10,8), %rdx       # rdx = n * 8 (bytes per row)
    movq    %r10, %rbx
    andq    $-4, %rbx             # rbx = n_vec4 = n & ~3 (number of elements in vector loop)

    movapd  %xmm0, %xmm2          # xmm2 = alpha
    movapd  %xmm1, %xmm3          # xmm3 = beta

    xorq    %rax, %rax            # rax = i = 0

.outer_loop:
    vxorpd  %ymm0, %ymm0, %ymm0   # tmp accumulator (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1   # y accumulator (4 doubles)

    xorq    %rdi, %rdi            # rdi = j = 0

.vec_loop:
    cmpq    %rbx, %rdi
    jge     .vec_loop_end

    vmovupd (%r11,%rdi,8), %ymm4          # load 4 doubles from A row
    vmovupd (%r11,%r12,%rdi,8), %ymm5     # load 4 doubles from B row
    vmovupd (%r8,%rdi,8), %ymm6           # load 4 doubles from x

    vmulpd  %ymm6, %ymm4, %ymm4           # A * x
    vmulpd  %ymm6, %ymm5, %ymm5           # B * x
    vaddpd  %ymm4, %ymm0, %ymm0           # accumulate tmp
    vaddpd  %ymm5, %ymm1, %ymm1           # accumulate y

    addq    $4, %rdi
    jmp     .vec_loop

.vec_loop_end:
    # Horizontal sum of ymm0 -> xmm0 (tmp_i)
    vextractf128 $1, %ymm0, %xmm4
    vaddpd       %xmm4, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0

    # Horizontal sum of ymm1 -> xmm1 (y_i)
    vextractf128 $1, %ymm1, %xmm4
    vaddpd       %xmm4, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1

    # Remainder loop (scalar)
    cmpq    %r10, %rdi
    jge     .rem_loop_end

.rem_loop:
    vmovsd  (%r11,%rdi,8), %xmm4          # A[i*n + j]
    vmovsd  (%r11,%r12,%rdi,8), %xmm5     # B[i*n + j]
    vmovsd  (%r8,%rdi,8), %xmm6           # x[j]

    vmulsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm0, %xmm0           # tmp_i += ...
    vaddsd  %xmm5, %xmm1, %xmm1           # y_i   += ...

    incq    %rdi
    cmpq    %r10, %rdi
    jl      .rem_loop

.rem_loop_end:
    # Store tmp[i] = tmp_i
    vmovsd  %xmm0, (%rcx,%rax,8)

    # y_i = alpha * tmp_i + beta * y_i
    vmulsd  %xmm2, %xmm0, %xmm0           # alpha * tmp_i
    vmulsd  %xmm3, %xmm1, %xmm1           # beta * y_i
    vaddsd  %xmm1, %xmm0, %xmm0           # y_i

    # Store y[i]
    vmovsd  %xmm0, (%r9,%rax,8)

    # Advance to next row
    addq    %rdx, %r11                    # A_row_ptr += n*8
    incq    %rax
    cmpq    %r10, %rax
    jne     .outer_loop

    # Restore callee-saved registers and return
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
