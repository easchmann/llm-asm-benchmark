.text
.globl mm3
.type mm3, @function

# Stack temporary offsets (relative to %rsp after `sub $128, %rsp')
.set TEMP_M, 0
.set TEMP_K, 8
.set TEMP_N, 16
.set TEMP_A_BASE, 24
.set TEMP_B_BASE, 32
.set TEMP_C_BASE, 40
.set TEMP_K8, 48
.set TEMP_N8, 56
.set TEMP_A_ROW, 64
.set TEMP_C_ROW, 72
.set TEMP_VEC_END, 80
.set TEMP_ROW_END, 88

.macro DO_MATMUL
# Input: %rdx=M, %rcx=K, %r8=N, %r9=A_base, %r10=B_base, %r11=C_base
# Uses caller-saved registers only. Clobbers %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11, %ymm0-%ymm3.
# Stack temps at TEMP_* are used.

    # Save parameters to stack
    movq %rdx, TEMP_M(%rsp)
    movq %rcx, TEMP_K(%rsp)
    movq %r8,  TEMP_N(%rsp)
    movq %r9,  TEMP_A_BASE(%rsp)
    movq %r10, TEMP_B_BASE(%rsp)
    movq %r11, TEMP_C_BASE(%rsp)

    # Compute K8 = K*8, N8 = N*8
    movq %rcx, %rax
    shlq $3, %rax
    movq %rax, TEMP_K8(%rsp)
    movq %r8, %rax
    shlq $3, %rax
    movq %rax, TEMP_N8(%rsp)

    # Initialize A_row = A_base, C_row = C_base
    movq %r9, TEMP_A_ROW(%rsp)
    movq %r11, TEMP_C_ROW(%rsp)

i_loop:
    # Load M, decrement, check
    movq TEMP_M(%rsp), %rdx
    testq %rdx, %rdx
    jz end_i_loop
    decq %rdx
    movq %rdx, TEMP_M(%rsp)

    # Zero C_row
    movq TEMP_C_ROW(%rsp), %rdi
    movq TEMP_N(%rsp), %r9
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rdi, %rax
    testq %r9, %r9
    jz zero_done
    movq %r9, %rcx
    shrq $2, %rcx
    jz zero_scalar
zero_vec:
    vmovupd %ymm0, (%rax)
    addq $32, %rax
    decq %rcx
    jnz zero_vec
zero_scalar:
    andq $3, %r9
    jz zero_done
zero_scalar_loop:
    vmovsd %xmm0, (%rax)
    addq $8, %rax
    decq %r9
    jnz zero_scalar_loop
zero_done:

    # k loop setup
    movq TEMP_K(%rsp), %rcx
    testq %rcx, %rcx
    jz k_loop_done
    movq TEMP_B_BASE(%rsp), %rax       # B_row
    movq TEMP_A_ROW(%rsp), %r8         # A_elem
    movq TEMP_C_ROW(%rsp), %rdi        # C_row

    # vec_end = C_row + (N & -4)*8
    movq TEMP_N(%rsp), %r9
    andq $-4, %r9
    shlq $3, %r9
    addq %rdi, %r9
    movq %r9, TEMP_VEC_END(%rsp)

    # row_end = C_row + N8
    movq TEMP_N8(%rsp), %r9
    addq %rdi, %r9
    movq %r9, TEMP_ROW_END(%rsp)

k_loop:
    # Load and broadcast a
    vmovsd (%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized j loop
    movq TEMP_C_ROW(%rsp), %rdx        # C_ptr
    movq %rax, %rsi                    # B_ptr
vec_loop:
    cmpq TEMP_VEC_END(%rsp), %rdx
    jae vec_done
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    addq $32, %rdx
    addq $32, %rsi
    jmp vec_loop
vec_done:
    # Remainder loop
    cmpq TEMP_ROW_END(%rsp), %rdx
    jae rem_done
rem_loop:
    vmovsd (%rsi), %xmm2
    vmovsd (%rdx), %xmm3
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rdx)
    addq $8, %rdx
    addq $8, %rsi
    cmpq TEMP_ROW_END(%rsp), %rdx
    jb rem_loop
rem_done:

    # Next k
    addq $8, %r8
    addq TEMP_N8(%rsp), %rax
    decq %rcx
    jnz k_loop

k_loop_done:
    # Next i: update C_row and A_row
    addq TEMP_N8(%rsp), TEMP_C_ROW(%rsp)
    addq TEMP_K8(%rsp), TEMP_A_ROW(%rsp)
    jmp i_loop

end_i_loop:
.endm

mm3:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $128, %rsp          # temporary stack space (16-byte aligned)

    # Save parameters into callee-saved registers
    movq %rdi, %rbx          # ni
    movq %rsi, %rbp          # nj
    movq %rdx, %r12          # nk
    movq %rcx, %r13          # nl
    movq %r8,  %r14          # nm
    movq %r9,  %r15          # E

    # Stack arguments (after pushes and subq $128):
    # %rsp+128 -> saved %r15
    # %rsp+136 -> saved %r14
    # %rsp+144 -> saved %r13
    # %rsp+152 -> saved %r12
    # %rsp+160 -> saved %rbx
    # %rsp+168 -> saved %rbp
    # %rsp+176 -> return address
    # %rsp+184 -> A
    # %rsp+192 -> B
    # %rsp+200 -> F
    # %rsp+208 -> C
    # %rsp+216 -> D
    # %rsp+224 -> G

    # ============================================================
    # 1) E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    # ============================================================
    movq %rbx, %rdx          # M = ni
    movq %r12, %rcx          # K = nk
    movq %rbp, %r8           # N = nj
    movq 184(%rsp), %r9      # A
    movq 192(%rsp), %r10     # B
    movq %r15, %r11          # C = E
    DO_MATMUL

    # ============================================================
    # 2) F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    # ============================================================
    movq %rbp, %rdx          # M = nj
    movq %r14, %rcx          # K = nm
    movq %r13, %r8           # N = nl
    movq 208(%rsp), %r9      # C (input matrix C)
    movq 216(%rsp), %r10     # D
    movq 200(%rsp), %r11     # F
    DO_MATMUL

    # ============================================================
    # 3) G = E * F   (ni x nj) * (nj x nl) -> ni x nl
    # ============================================================
    movq %rbx, %rdx          # M = ni
    movq %rbp, %rcx          # K = nj
    movq %r13, %r8           # N = nl
    movq %r15, %r9           # E
    movq 200(%rsp), %r10     # F
    movq 224(%rsp), %r11     # G
    DO_MATMUL

    # Epilogue
    addq $128, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
