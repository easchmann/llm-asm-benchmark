    .text
    .globl trmv
    .type trmv, @function

trmv:
    # System V: rdi=n, rsi=L, rdx=x, rcx=y

    # Save caller-saved registers we use (r8-r11) — not needed for caller-saved in SysV,
    # but we use them without saving/restoring since they are caller-saved.

    xor    %r8, %r8                # i = 0
    # r10 = i+1, r11 = (i+1) & -4

.row_loop:
    cmp    %rdi, %r8               # i < n ?
    jge    .done

    lea    1(%r8), %r10            # r10 = i+1
    mov    %r10, %r11
    and    $-4, %r11               # r11 = floor((i+1)/4)*4

    vxorpd %ymm0, %ymm0, %ymm0     # accumulator zero

    xor    %r9, %r9                # j = 0
    # vector part: while j < r11
    cmp    %r11, %r9
    jge    .vec_done

.vec_loop:
    vmovupd (%rsi,%r9,8), %ymm1    # L[i][j..j+3]
    vmulpd (%rdx,%r9,8), %ymm1, %ymm1   # * x[j..j+3]
    vaddpd %ymm1, %ymm0, %ymm0     # add to accumulator
    add    $4, %r9
    cmp    %r11, %r9
    jl     .vec_loop

.vec_done:
    # horizontal sum of ymm0 into scalar (xmm0)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    # low 64 bits contain sum
    vmovq  %xmm0, %xmm2            # move to xmm2 for scalar accumulate

    # scalar part: j from r11 to i inclusive
    mov    %r11, %r9
    cmp    %r10, %r9               # j <= i?
    jge    .scalar_done

.scalar_loop:
    movsd  (%rsi,%r9,8), %xmm1     # L[i][j]
    mulsd  (%rdx,%r9,8), %xmm1     # * x[j]
    addsd  %xmm1, %xmm2            # sum +=
    inc    %r9
    cmp    %r10, %r9
    jl     .scalar_loop

.scalar_done:
    movsd  %xmm2, (%rcx,%r8,8)     # y[i] = sum

    # advance row pointer: rsi += 8*n
    lea    (%rsi,%rdi,8), %rsi

    inc    %r8
    jmp    .row_loop

.done:
    vzeroupper
    ret
    .size trmv, .-trmv
