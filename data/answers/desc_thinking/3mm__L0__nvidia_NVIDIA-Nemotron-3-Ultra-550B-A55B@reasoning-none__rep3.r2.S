#include <sys/syscall.h>

.text
.global mm3
.type mm3, @function
mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments (System V AMD64 ABI)
    # RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=nm
    # R9=E, Stack: A, B, F, C, D, G
    movq %rdi, %r13   # ni
    movq %rsi, %r14   # nj
    movq %rdx, %r15   # nk
    movq %rcx, %r12   # nl
    movq %r8,  %rbp   # nm
    movq %r9,  %rdi   # E
    # Stack after 6 pushes (48 bytes) + return address (8 bytes) = 56 bytes offset to first stack arg
    movq 56(%rsp), %rsi   # A
    movq 64(%rsp), %rdx   # B
    movq 72(%rsp), %rcx   # F
    movq 80(%rsp), %r8    # C
    movq 88(%rsp), %r9    # D
    movq 96(%rsp), %r11   # G

    # Registers mapping:
    # R13=ni, R14=nj, R15=nk, R12=nl, RBP=nm
    # RDI=E (ni x nj), RSI=A (ni x nk), RDX=B (nk x nj)
    # RCX=F (nj x nl), R8=C (nj x nm), R9=D (nm x nl)
    # R11=G (ni x nl)

    # ============================================================
    # Step 1: Compute E = A * B  (ni x nj) = (ni x nk) * (nk x nj)
    # Loop order: i (0..ni-1), k (0..nk-1), j (0..nj-1 step 4)
    # ============================================================

    # Zero E matrix
    movq %r13, %rax
    imulq %r14, %rax            # ni * nj
    salq $3, %rax               # size in bytes
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rdi, %r10             # E base
    movq %rax, %rbx
    shrq $4, %rbx               # count of 32-byte chunks
    jz .step1_zero_rem
.step1_zero_vec:
    vmovupd %ymm0, (%r10)
    addq $32, %r10
    decq %rbx
    jnz .step1_zero_vec
.step1_zero_rem:
    movq %rax, %rbx
    andq $31, %rbx
    shrq $3, %rbx               # remaining doubles
    jz .step1_compute
.step1_zero_scalar:
    vmovsd %xmm0, (%r10)
    addq $8, %r10
    decq %rbx
    jnz .step1_zero_scalar

.step1_compute:
    movq %rdi, %r10             # Restore E base to r10
    movq %rdx, %r11             # Save B base to r11 (callee-saved, was G)
    xorq %rax, %rax             # i = 0
.loop_i1:
    cmpq %r13, %rax
    jge .step1_done

    xorq %rbx, %rbx             # k = 0
.loop_k1:
    cmpq %r15, %rbx
    jge .next_i1

    # Broadcast A[i, k]
    movq %rax, %rdx
    imulq %r15, %rdx            # i * nk
    addq %rbx, %rdx             # + k
    vmovsd (%rsi, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1   # ymm1 = A[i,k] * 4

    xorq %rcx, %rcx             # j = 0
.loop_j1_vec:
    leaq 4(%rcx), %rdx
    cmpq %r14, %rdx
    jg .loop_j1_scalar

    # Load B[k, j:j+4] (contiguous in memory)
    movq %rbx, %rdx
    imulq %r14, %rdx            # k * nj
    addq %rcx, %rdx             # + j
    vmovupd (%r11, %rdx, 8), %ymm2   # Load 4 doubles from B (base in r11)

    # Load E[i, j:j+4]
    movq %rax, %rdx
    imulq %r14, %rdx            # i * nj
    addq %rcx, %rdx             # + j
    vmovupd (%r10, %rdx, 8), %ymm3

    # FMA: E += A * B
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r10, %rdx, 8)

    addq $4, %rcx
    jmp .loop_j1_vec

.loop_j1_scalar:
    cmpq %r14, %rcx
    jge .next_k1

.loop_j1_scalar_loop:
    # Scalar: E[i,j] += A[i,k] * B[k,j]
    movq %rax, %rdx
    imulq %r15, %rdx
    addq %rbx, %rdx
    vmovsd (%rsi, %rdx, 8), %xmm3   # A[i,k]

    movq %rbx, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    vmovsd (%r11, %rdx, 8), %xmm4   # B[k,j]

    movq %rax, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    vmovsd (%r10, %rdx, 8), %xmm5   # E[i,j]

    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm5, %xmm5
    vmovsd %xmm5, (%r10, %rdx, 8)

    incq %rcx
    cmpq %r14, %rcx
    jl .loop_j1_scalar_loop

.next_k1:
    incq %rbx
    jmp .loop_k1

.next_i1:
    incq %rax
    jmp .loop_i1

.step1_done:

    # ============================================================
    # Step 2: Compute F = C * D  (nj x nl) = (nj x nm) * (nm x nl)
    # Loop order: i (0..nj-1), k (0..nm-1), j (0..nl-1 step 4)
    # ============================================================
    # Registers:
    # R14=nj, RBP=nm, R12=nl
    # R8=C, R9=D, RCX=F
    # Zero F
    movq %r14, %rax
    imulq %r12, %rax            # nj * nl
    salq $3, %rax               # bytes
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rcx, %r10             # F base
    movq %rax, %rbx
    shrq $4, %rbx
    jz .step2_zero_rem
.step2_zero_vec:
    vmovupd %ymm0, (%r10)
    addq $32, %r10
    decq %rbx
    jnz .step2_zero_vec
.step2_zero_rem:
    movq %rax, %rbx
    andq $31, %rbx
    shrq $3, %rbx
    jz .step2_compute
.step2_zero_scalar:
    vmovsd %xmm0, (%r10)
    addq $8, %r10
    decq %rbx
    jnz .step2_zero_scalar

.step2_compute:
    movq %rcx, %r10             # F base
    xorq %rax, %rax             # i = 0
.loop_i2:
    cmpq %r14, %rax
    jge .step2_done

    xorq %rbx, %rbx             # k = 0
.loop_k2:
    cmpq %rbp, %rbx
    jge .next_i2

    # Broadcast C[i, k]
    movq %rax, %rdx
    imulq %rbp, %rdx            # i * nm
    addq %rbx, %rdx             # + k
    vmovsd (%r8, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorq %rcx, %rcx             # j = 0
.loop_j2_vec:
    leaq 4(%rcx), %rdx
    cmpq %r12, %rdx
    jg .loop_j2_scalar

    # Load D[k, j:j+4]
    movq %rbx, %rdx
    imulq %r12, %rdx            # k * nl
    addq %rcx, %rdx             # + j
    vmovupd (%r9, %rdx, 8), %ymm2

    # Load F[i, j:j+4]
    movq %rax, %rdx
    imulq %r12, %rdx            # i * nl
    addq %rcx, %rdx
    vmovupd (%r10, %rdx, 8), %ymm3

    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r10, %rdx, 8)

    addq $4, %rcx
    jmp .loop_j2_vec

.loop_j2_scalar:
    cmpq %r12, %rcx
    jge .next_k2

.loop_j2_scalar_loop:
    movq %rax, %rdx
    imulq %rbp, %rdx
    addq %rbx, %rdx
    vmovsd (%r8, %rdx, 8), %xmm3

    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rcx, %rdx
    vmovsd (%r9, %rdx, 8), %xmm4

    movq %rax, %rdx
    imulq %r12, %rdx
    addq %rcx, %rdx
    vmovsd (%r10, %rdx, 8), %xmm5

    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm5, %xmm5
    vmovsd %xmm5, (%r10, %rdx, 8)

    incq %rcx
    cmpq %r12, %rcx
    jl .loop_j2_scalar_loop

.next_k2:
    incq %rbx
    jmp .loop_k2

.next_i2:
    incq %rax
    jmp .loop_i2

.step2_done:

    # ============================================================
    # Step 3: Compute G = E * F  (ni x nl) = (ni x nj) * (nj x nl)
    # Loop order: i (0..ni-1), k (0..nj-1), j (0..nl-1 step 4)
    # ============================================================
    # Registers:
    # R13=ni, R14=nj, R12=nl
    # RDI=E, RCX=F, R11=G (Note: R11 currently holds B base from Step 1. Restore G from stack)
    movq 96(%rsp), %r11         # Restore G base

    # Zero G
    movq %r13, %rax
    imulq %r12, %rax            # ni * nl
    salq $3, %rax               # bytes
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r11, %r10             # G base
    movq %rax, %rbx
    shrq $4, %rbx
    jz .step3_zero_rem
.step3_zero_vec:
    vmovupd %ymm0, (%r10)
    addq $32, %r10
    decq %rbx
    jnz .step3_zero_vec
.step3_zero_rem:
    movq %rax, %rbx
    andq $31, %rbx
    shrq $3, %rbx
    jz .step3_compute
.step3_zero_scalar:
    vmovsd %xmm0, (%r10)
    addq $8, %r10
    decq %rbx
    jnz .step3_zero_scalar

.step3_compute:
    movq %r11, %r10             # G base
    movq %rdi, %r8              # E base
    movq %rcx, %r9              # F base
    xorq %rax, %rax             # i = 0
.loop_i3:
    cmpq %r13, %rax
    jge .step3_done

    xorq %rbx, %rbx             # k = 0
.loop_k3:
    cmpq %r14, %rbx
    jge .next_i3

    # Broadcast E[i, k]
    movq %rax, %rdx
    imulq %r14, %rdx            # i * nj
    addq %rbx, %rdx             # + k
    vmovsd (%r8, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorq %rcx, %rcx             # j = 0
.loop_j3_vec:
    leaq 4(%rcx), %rdx
    cmpq %r12, %rdx
    jg .loop_j3_scalar

    # Load F[k, j:j+4]
    movq %rbx, %rdx
    imulq %r12, %rdx            # k * nl
    addq %rcx, %rdx             # + j
    vmovupd (%r9, %rdx, 8), %ymm2

    # Load G[i, j:j+4]
    movq %rax, %rdx
    imulq %r12, %rdx            # i * nl
    addq %rcx, %rdx
    vmovupd (%r10, %rdx, 8), %ymm3

    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r10, %rdx, 8)

    addq $4, %rcx
    jmp .loop_j3_vec

.loop_j3_scalar:
    cmpq %r12, %rcx
    jge .next_k3

.loop_j3_scalar_loop:
    movq %rax, %rdx
    imulq %r14, %rdx
    addq %rbx, %rdx
    vmovsd (%r8, %rdx, 8), %xmm3

    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rcx, %rdx
    vmovsd (%r9, %rdx, 8), %xmm4

    movq %rax, %rdx
    imulq %r12, %rdx
    addq %rcx, %rdx
    vmovsd (%r10, %rdx, 8), %xmm5

    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm5, %xmm5
    vmovsd %xmm5, (%r10, %rdx, 8)

    incq %rcx
    cmpq %r12, %rcx
    jl .loop_j3_scalar_loop

.next_k3:
    incq %rbx
    jmp .loop_k3

.next_i3:
    incq %rax
    jmp .loop_i3

.step3_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm3, .-mm3
