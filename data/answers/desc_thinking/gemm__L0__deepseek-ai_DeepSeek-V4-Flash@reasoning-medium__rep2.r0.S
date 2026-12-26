    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

gemm:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Move integer arguments to callee-saved regs
    mov %rdi, %r12          # ni
    mov %rsi, %r13          # nj
    mov %rdx, %r14          # nk
    mov %rcx, %r15          # C (base pointer)

    # Save beta in xmm4 (xmm0 must keep alpha, xmm1 is not safe to clobber)
    movapd %xmm1, %xmm4

    # i = 0
    xor %rbx, %rbx
.Li_loop:
    cmp %r12, %rbx
    jge .Ldone

    # C_row = C + i*nj
    mov %rbx, %rax
    imul %r13, %rax         # i*nj
    lea (%r15,%rax,8), %rdi # rdi = C_row

    # --- Scale C_row by beta ---
    mov %r13, %rcx          # loop count = nj
    xor %rax, %rax          # j = 0
    vbroadcastsd %xmm4, %ymm5

    cmp $4, %rcx
    jl .Lscale_scalar
.Lscale_vec:
    vmovupd (%rdi,%rax,8), %ymm1
    vmulpd %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    add $4, %rax
    sub $4, %rcx
    cmp $4, %rcx
    jge .Lscale_vec
    test %rcx, %rcx
    jz .Lscale_done
.Lscale_scalar:
    vmovsd (%rdi,%rax,8), %xmm1
    vmulsd %xmm4, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax,8)
    inc %rax
    dec %rcx
    jnz .Lscale_scalar
.Lscale_done:

    # --- Accumulate over k: C_row += alpha * A[i][k] * B[k][*] ---
    xor %r11, %r11          # k = 0
.Lk_loop:
    cmp %r14, %r11
    jge .Lk_end

    # a = A[i*nk + k]
    mov %rbx, %rax
    imul %r14, %rax         # i*nk
    add %r11, %rax          # i*nk + k
    vmovsd (%r8,%rax,8), %xmm3   # a
    vmulsd %xmm0, %xmm3, %xmm3   # a_alpha = alpha * a
    vbroadcastsd %xmm3, %ymm3

    # B_row = B + k*nj
    mov %r11, %rax
    imul %r13, %rax         # k*nj
    lea (%r9,%rax,8), %rsi  # rsi = B_row

    # Inner loop over j: C[j] += a_alpha * B_row[j]
    mov %r13, %rcx          # loop count = nj
    xor %rax, %rax          # j = 0
    cmp $4, %rcx
    jl .Lacc_scalar
.Lacc_vec:
    vmovupd (%rsi,%rax,8), %ymm1   # load B
    vmulpd %ymm3, %ymm1, %ymm1     # temp = a_alpha * B
    vmovupd (%rdi,%rax,8), %ymm2   # load C
    vaddpd %ymm1, %ymm2, %ymm2     # C += temp
    vmovupd %ymm2, (%rdi,%rax,8)
    add $4, %rax
    sub $4, %rcx
    cmp $4, %rcx
    jge .Lacc_vec
    test %rcx, %rcx
    jz .Lacc_done
.Lacc_scalar:
    vmovsd (%rsi,%rax,8), %xmm1    # B[j]
    vmulsd %xmm3, %xmm1, %xmm1     # temp
    vmovsd (%rdi,%rax,8), %xmm2    # C[j]
    vaddsd %xmm1, %xmm2, %xmm2     # C[j] += temp
    vmovsd %xmm2, (%rdi,%rax,8)
    inc %rax
    dec %rcx
    jnz .Lacc_scalar
.Lacc_done:

    inc %r11
    jmp .Lk_loop
.Lk_end:

    inc %rbx
    jmp .Li_loop
.Ldone:

    # Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size gemm, .-gemm
