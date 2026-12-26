.section .text
.globl trmv
.type trmv, @function

trmv:
    # System V AMD64 calling convention:
    # RDI = n, RSI = L, RDX = x, RCX = y

    # Register assignment (all caller-saved):
    # R8  = row_ptr (current row base, initially L)
    # R9  = x_base
    # R10 = y_base
    # RDX = n8 = n * 8 (byte stride between rows)
    # RAX = outer loop index i
    # RCX = reused: vec_iters, then end_ptr
    # RSI = L_cur (running pointer in current row)
    # R11 = x_cur (running pointer in x)
    # YMM0 = vector accumulator
    # YMM1, YMM2 = vector temporaries
    # XMM0 = scalar accumulator (after reduction)
    # XMM1, XMM2 = scalar temporaries

    mov     %rsi, %r8            # row_ptr = L
    mov     %rdx, %r9            # x_base = x
    mov     %rcx, %r10           # y_base = y
    mov     %rdi, %rdx           # n -> RDX
    shl     $3, %rdx             # n8 = n * 8
    xor     %rax, %rax           # i = 0

.outer_loop:
    cmp     %rdi, %rax
    jge     .done                # if i >= n, exit

    mov     %r8, %rsi            # L_cur = row_ptr
    mov     %r9, %r11            # x_cur = x_base
    vxorpd  %ymm0, %ymm0, %ymm0  # clear vector accumulator

    # vec_iters = (i + 1) >> 2
    mov     %rax, %rcx
    inc     %rcx                 # rcx = i + 1
    shr     $2, %rcx             # rcx = (i+1)/4
    jz      .scalar_loop         # skip vector loop if no full chunks

.vector_loop:
    vmovupd (%rsi), %ymm1        # load 4 doubles from L
    vmovupd (%r11), %ymm2        # load 4 doubles from x
    vfmadd231pd %ymm1, %ymm2, %ymm0  # acc += L * x
    add     $32, %rsi            # advance 4*8 bytes
    add     $32, %r11
    dec     %rcx
    jnz     .vector_loop

    # Horizontal reduction of YMM0 -> XMM0 (sum of 4 lanes)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0  # low 64 bits = total sum

.scalar_loop:
    # end_ptr = row_ptr + (i+1)*8
    lea     1(%rax), %rcx        # rcx = i + 1
    shl     $3, %rcx             # rcx = (i+1)*8
    add     %r8, %rcx            # rcx = end_ptr

.scalar_loop_body:
    cmp     %rsi, %rcx
    jle     .store_result        # if L_cur >= end_ptr, done
    vmovsd  (%rsi), %xmm1
    vmovsd  (%r11), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %r11
    jmp     .scalar_loop_body

.store_result:
    vmovsd  %xmm0, (%r10,%rax,8) # y[i] = accumulated sum

    # Advance to next row
    add     %rdx, %r8            # row_ptr += n8
    inc     %rax                 # i++
    jmp     .outer_loop

.done:
    ret

.size trmv, .-trmv
