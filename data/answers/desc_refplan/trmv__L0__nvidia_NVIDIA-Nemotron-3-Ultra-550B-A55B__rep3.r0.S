.section .text
.globl trmv
.type trmv, @function
trmv:
    mov rax, rdi            # rax = n
    shl rax, 3              # rax = n * 8 (row stride in bytes)
    xor r8, r8              # r8 = i = 0

.outer_loop:
    cmp r8, rdi             # compare i with n
    jge .done               # if i >= n, exit

    # row_limit = i + 1 (number of valid elements in this row)
    mov r10, r8
    inc r10                 # r10 = i + 1
    # vec_limit = largest multiple of 4 <= row_limit
    mov r11, r10
    and r11, -4             # r11 = (i + 1) & -4

    vxorpd ymm0, ymm0, ymm0 # clear 4-lane accumulator
    xor r9, r9              # r9 = j = 0

.vector_loop:
    cmp r9, r11
    jge .vector_done        # if j >= vec_limit, break

    vmovupd ymm1, [rsi + r9*8]   # load L[i, j..j+3]
    vmovupd ymm2, [rdx + r9*8]   # load x[j..j+3]
    vmulpd ymm1, ymm1, ymm2      # multiply
    vaddpd ymm0, ymm0, ymm1      # accumulate
    add r9, 4
    jmp .vector_loop

.vector_done:
    # horizontal sum of ymm0 (4 doubles) -> xmm0 (scalar)
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0

.scalar_loop:
    cmp r9, r10
    jge .scalar_done        # if j >= row_limit, break

    vmovsd xmm1, [rsi + r9*8]   # load L[i, j]
    vmovsd xmm2, [rdx + r9*8]   # load x[j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc r9
    jmp .scalar_loop

.scalar_done:
    vmovsd [rcx + r8*8], xmm0   # store y[i]

    add rsi, rax            # advance to next row (rsi += n*8)
    inc r8                  # i++
    jmp .outer_loop

.done:
    vzeroupper
    ret
