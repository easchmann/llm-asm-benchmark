.section .text
.globl trmv
.type trmv, @function
trmv:
    mov %rdi, %rax            # rax = n
    shl $3, %rax              # rax = n * 8 (row stride in bytes)
    xor %r8, %r8              # r8 = i = 0

.outer_loop:
    cmp %rdi, %r8             # compare i with n
    jge .done                 # if i >= n, exit

    # row_limit = i + 1 (number of valid elements in this row)
    mov %r8, %r10
    inc %r10                  # r10 = i + 1
    # vec_limit = largest multiple of 4 <= row_limit
    mov %r10, %r11
    and $ -4, %r11            # r11 = (i + 1) & -4

    vxorpd %ymm0, %ymm0, %ymm0 # clear 4-lane accumulator
    xor %r9, %r9              # r9 = j = 0

.vector_loop:
    cmp %r11, %r9
    jge .vector_done          # if j >= vec_limit, break

    vmovupd (%rsi, %r9, 8), %ymm1   # load L[i, j..j+3]
    vmovupd (%rdx, %r9, 8), %ymm2   # load x[j..j+3]
    vmulpd %ymm1, %ymm2, %ymm1      # multiply
    vaddpd %ymm1, %ymm0, %ymm0      # accumulate
    add $4, %r9
    jmp .vector_loop

.vector_done:
    # horizontal sum of ymm0 (4 doubles) -> xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.scalar_loop:
    cmp %r10, %r9
    jge .scalar_done        # if j >= row_limit, break

    vmovsd (%rsi, %r9, 8), %xmm1   # load L[i, j]
    vmovsd (%rdx, %r9, 8), %xmm2   # load x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r9
    jmp .scalar_loop

.scalar_done:
    vmovsd %xmm0, (%rcx, %r8, 8)   # store y[i]

    add %rax, %rsi            # advance to next row (rsi += n*8)
    inc %r8                   # i++
    jmp .outer_loop

.done:
    vzeroupper
    ret
