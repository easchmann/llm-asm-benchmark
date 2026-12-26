.text
.globl bicg
.type bicg, @function
bicg:
    # Prologue: save callee-saved registers and set up frame pointer
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into callee-saved registers for preservation
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # s
    # %r8  = q (caller-saved, keep in %r8)
    # %r9  = p (caller-saved, keep in %r9)
    movq    16(%rbp), %r10    # r (7th argument on stack)

    # Compute row stride in bytes: stride = m * 8
    movq    %r12, %rdi
    shlq    $3, %rdi          # %rdi = m * 8

    # Initialize s[0..m-1] to 0.0
    vxorpd  %ymm0, %ymm0, %ymm0       # ymm0 = 0
    xorq    %rcx, %rcx                # j = 0
    movq    %r12, %rsi
    subq    $4, %rsi                  # %rsi = m - 4 (for vector loop limit)
    cmpq    %r12, $4
    jl      init_scalar_loop
init_vec_loop:
    vmovupd %ymm0, (%r15, %rcx, 8)    # store 4 zeros
    addq    $4, %rcx
    cmpq    %rcx, %rsi
    jge     init_scalar_loop
    jmp     init_vec_loop
init_scalar_loop:
    cmpq    %rcx, %r12
    jge     end_init
    vmovsd  %xmm0, (%r15, %rcx, 8)    # store one zero
    incq    %rcx
    jmp     init_scalar_loop
end_init:

    # Choose outer loop version based on m
    cmpq    $4, %r12
    jl      outer_loop_scalar

    # ---------- Outer loop for m >= 4 (vectorized inner loop) ----------
    movq    %r12, %rsi
    subq    $4, %rsi                  # %rsi = m - 4 (vector loop limit)
    movq    %r14, %rdx                # %rdx = current row pointer (A)
    xorq    %r11, %r11                # i = 0

outer_vec_loop:
    # Load r[i] and broadcast to ymm1
    vmovsd  (%r10, %r11, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Zero accumulators
    vxorpd  %ymm5, %ymm5, %ymm5       # vector dot accumulator
    vxorpd  %xmm7, %xmm7, %xmm7       # scalar dot accumulator (for remainder)
    xorq    %rcx, %rcx                # j = 0

    # Vector inner loop (process 4 columns per iteration)
    cmpq    %rcx, %rsi
    ja      vec_inner_done
vec_inner_loop:
    vmovupd (%rdx, %rcx, 8), %ymm2    # load row segment (4 doubles)
    vmovupd (%r9, %rcx, 8), %ymm3     # load p segment
    vmovupd (%r15, %rcx, 8), %ymm4    # load s segment

    vfmadd231pd %ymm1, %ymm2, %ymm4   # s += row * r_i
    vmovupd %ymm4, (%r15, %rcx, 8)    # store s

    vmulpd  %ymm2, %ymm3, %ymm6       # row * p
    vaddpd  %ymm6, %ymm5, %ymm5       # accumulate dot product

    addq    $4, %rcx
    cmpq    %rcx, %rsi
    jbe     vec_inner_loop

vec_inner_done:
    # Scalar remainder loop (for m % 4 != 0)
    cmpq    %rcx, %r12
    jge     scalar_done
scalar_inner_loop:
    vmovsd  (%rdx, %rcx, 8), %xmm2    # row[j]
    vmovsd  (%r9, %rcx, 8), %xmm3     # p[j]
    vmovsd  (%r15, %rcx, 8), %xmm4    # s[j]

    vmulsd  %xmm2, %xmm1, %xmm5       # row[j] * r_i
    vaddsd  %xmm5, %xmm4, %xmm4       # s[j] += ...
    vmovsd  %xmm4, (%r15, %rcx, 8)    # store s[j]

    vmulsd  %xmm2, %xmm3, %xmm5       # row[j] * p[j]
    vaddsd  %xmm5, %xmm7, %xmm7       # accumulate scalar dot

    incq    %rcx
    cmpq    %rcx, %r12
    jl      scalar_inner_loop

scalar_done:
    # Horizontal sum of vector dot accumulator (ymm5)
    vhaddpd %ymm5, %ymm5
    vhaddpd %ymm5, %ymm5
    vmovsd  %xmm5, %xmm6              # extract sum (low 64 bits)
    vaddsd  %xmm7, %xmm6, %xmm6       # add scalar remainder
    vmovsd  %xmm6, (%r8, %r11, 8)     # store q[i]

    # Advance to next row
    incq    %r11
    addq    %rdi, %rdx                # row_ptr += stride
    cmpq    %r11, %r13
    jl      outer_vec_loop

    jmp     end_outer

    # ---------- Outer loop for m < 4 (scalar only) ----------
outer_loop_scalar:
    movq    %r14, %rdx                # row_ptr = A
    xorq    %r11, %r11                # i = 0

outer_scalar_loop:
    vmovsd  (%r10, %r11, 8), %xmm1    # r_i
    vxorpd  %xmm7, %xmm7, %xmm7       # dot accumulator
    xorq    %rcx, %rcx                # j = 0

scalar_loop:
    cmpq    %rcx, %r12
    jge     scalar_loop_done
    vmovsd  (%rdx, %rcx, 8), %xmm2    # row[j]
    vmovsd  (%r9, %rcx, 8), %xmm3     # p[j]
    vmovsd  (%r15, %rcx, 8), %xmm4    # s[j]

    vmulsd  %xmm2, %xmm1, %xmm5       # row[j] * r_i
    vaddsd  %xmm5, %xmm4, %xmm4       # s[j] += ...
    vmovsd  %xmm4, (%r15, %rcx, 8)    # store s[j]

    vmulsd  %xmm2, %xmm3, %xmm5       # row[j] * p[j]
    vaddsd  %xmm5, %xmm7, %xmm7       # accumulate dot

    incq    %rcx
    jmp     scalar_loop

scalar_loop_done:
    vmovsd  %xmm7, (%r8, %r11, 8)     # store q[i]
    incq    %r11
    addq    %rdi, %rdx                # row_ptr += stride
    cmpq    %r11, %r13
    jl      outer_scalar_loop

end_outer:
    vzeroupper                        # avoid AVX-SSE transition penalty

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size bicg, .-bicg
