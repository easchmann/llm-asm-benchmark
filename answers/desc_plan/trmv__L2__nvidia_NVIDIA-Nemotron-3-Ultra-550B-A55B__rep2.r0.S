.section .text
.globl trmv
.type trmv, @function
trmv:
    # RDI = n, RSI = L, RDX = x, RCX = y
    mov     %rdi, %r10          # R10 = n
    mov     %rdi, %r11
    shl     $3, %r11            # R11 = n * 8 (row stride in bytes)

    mov     %rsi, %r8           # R8 = row_ptr (current row base address)
    # RDX = x_ptr (constant)
    # RCX = y_ptr (current output address)
    xor     %rdi, %rdi          # RDI = i (outer loop index, starts at 0)

.Louter_loop:
    cmp     %rdi, %r10          # compare i with n
    jle     .Louter_done        # if i >= n, exit

    # Compute vec_end = (i + 1) & ~3
    mov     %rdi, %rax
    inc     %rax
    and     $-4, %rax           # RAX = vec_end

    # Zero accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector loop: j = 0, 4, 8, ... < vec_end
    xor     %r9, %r9            # R9 = j
    test    %rax, %rax
    jz      .Lvector_done

.Lvector_loop:
    vmovupd (%r8,%r9,8), %ymm1      # load 4 doubles from L
    vmovupd (%rdx,%r9,8), %ymm2     # load 4 doubles from x
    vmulpd  %ymm2, %ymm1, %ymm1     # multiply
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $4, %r9
    cmp     %r9, %rax
    jg      .Lvector_loop

.Lvector_done:
    # Horizontal reduction of YMM0 -> XMM0 (sum in low 64 bits)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0

    # Remainder loop: j = vec_end .. i
    cmp     %rdi, %r9
    jg      .Lremainder_done

.Lremainder_loop:
    vmovsd  (%r8,%r9,8), %xmm1
    vmovsd  (%rdx,%r9,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r9
    cmp     %rdi, %r9
    jle     .Lremainder_loop

.Lremainder_done:
    # Store result
    vmovsd  %xmm0, (%rcx)

    # Advance to next row
    add     %r11, %r8           # row_ptr += n*8
    add     $8, %rcx            # y_ptr += 8
    inc     %rdi                # i++
    jmp     .Louter_loop

.Louter_done:
    vzeroupper
    ret

.size trmv, .-trmv
