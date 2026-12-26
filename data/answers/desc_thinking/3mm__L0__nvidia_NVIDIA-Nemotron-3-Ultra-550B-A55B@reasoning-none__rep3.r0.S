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

    # Load arguments
    movq %rdi, %r8   # ni
    movq %rsi, %r9   # nj
    movq %rdx, %r10  # nk
    movq %rcx, %r11  # nl
    movq 8(%rsp), %r12 # nm (on stack)
    # R8=ni, R9=nj, R10=nk, R11=nl, R12=nm
    # RDI=E, RSI=A, RDX=B, RCX=F, R8? No, registers overwritten.
    # SysV AMD64: RDI, RSI, RDX, RCX, R8, R9, then stack.
    # Arg1 ni -> RDI
    # Arg2 nj -> RSI
    # Arg3 nk -> RDX
    # Arg4 nl -> RCX
    # Arg5 nm -> R8
    # Arg6 E  -> R9
    # Arg7 A  -> Stack 0(%rsp) relative to entry? No, pushed regs change rsp.
    # Let's re-read args from stack frame.

    # Stack layout after pushes:
    # 0(%rsp) = r15
    # 8(%rsp) = r14
    # 16(%rsp)= r13
    # 24(%rsp)= r12
    # 32(%rsp)= rbp
    # 40(%rsp)= rbx
    # 48(%rsp)= return address
    # 56(%rsp)= Arg6 (E)
    # 64(%rsp)= Arg7 (A)
    # 72(%rsp)= Arg8 (B)
    # 80(%rsp)= Arg9 (F)
    # 88(%rsp)= Arg10 (C)
    # 96(%rsp)= Arg11 (D)
    # 104(%rsp)= Arg12 (G)

    movq 56(%rsp), %rdi  # E
    movq 64(%rsp), %rsi  # A
    movq 72(%rsp), %rdx  # B
    movq 80(%rsp), %rcx  # F
    movq 88(%rsp), %r8   # C
    movq 96(%rsp), %r9   # D
    movq 104(%rsp), %r11 # G
    # ni, nj, nk, nl, nm still in R8, R9, R10, R11, R12? No, R8, R9, R11, R12 overwritten.
    # Need to save ni, nj, nk, nl, nm first.

    # Re-load args properly
    # RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=nm
    # R9=E, Stack: A, B, F, C, D, G
    movq %rdi, %r13  # ni
    movq %rsi, %r14  # nj
    movq %rdx, %r15  # nk
    movq %rcx, %r12  # nl
    movq %r8, %rbp   # nm
    movq %r9, %rdi   # E
    movq 48(%rsp), %rsi  # A (56-8=48? No. 6 pushes = 48 bytes. Ret addr 8. Args start at 56.)
    # 6*8=48. Return address at 48(%rsp). Arg6 at 56(%rsp).
    movq 56(%rsp), %rdx  # B
    movq 64(%rsp), %rcx  # F
    movq 72(%rsp), %r8   # C
    movq 80(%rsp), %r9   # D
    movq 88(%rsp), %r11  # G

    # Registers:
    # R13 = ni
    # R14 = nj
    # R15 = nk
    # R12 = nl
    # RBP = nm
    # RDI = E (ni x nj)
    # RSI = A (ni x nk)
    # RDX = B (nk x nj)
    # RCX = F (nj x nl)
    # R8  = C (nj x nm)
    # R9  = D (nm x nl)
    # R11 = G (ni x nl)

    # ---- Step 1: Compute E = A * B (ni x nj) ----
    # E[i*nj + j] = sum_k A[i*nk + k] * B[k*nj + j]
    # Loop i -> ni, j -> nj, k -> nk
    # Blocking/Vectorization: Iterate i, j. Inner loop k vectorized.
    # We will use AVX2 (YMM registers, 4 doubles).
    # Outer loops: i (R13), j (R14).
    # Since nj and nk are runtime, we handle remainder loops.

    xorq %rax, %rax        # i = 0
.loop_i_E:
    cmpq %r13, %rax
    jge .done_E_i

    xorq %rbx, %rbx        # j = 0
.loop_j_E:
    cmpq %r14, %rbx
    jge .done_j_E

    # Initialize accumulator for E[i, j]
    vxorpd %ymm0, %ymm0, %ymm0  # Sum vector (4 doubles)
    vxorpd %ymm1, %ymm1, %ymm1  # Sum vector 2 (if unroll)
    # Actually, just scalar reduction at end. Use one YMM for 4 partial sums.
    # k loop
    xorq %rcx, %rcx        # k = 0
    vxorpd %ymm2, %ymm2, %ymm2 # Accumulator

.loop_k_E:
    cmpq %r15, %rcx
    jge .done_k_E_vec

    # Load 4 elements from A[i*nk + k]
    # A offset = i * nk + k
    movq %rax, %r10
    imulq %r15, %r10       # i * nk
    addq %rcx, %r10        # + k
    salq $3, %r10          # * 8
    vmovupd (%rsi, %r10), %ymm3 # Load 4 doubles from A

    # Load 4 elements from B[k*nj + j]
    # B is nk x nj. Row k, columns j, j+1, j+2, j+3? No, B[k*nj + j] is scalar.
    # We need B[k, j], B[k+1, j], B[k+2, j], B[k+3, j] for vector dot product?
    # Standard matmul: C[i,j] += A[i,k] * B[k,j].
    # Vectorizing k: Load A[i, k:k+4] (contiguous). Load B[k:k+4, j] (strided).
    # Strided load is slow. Better: Transpose B? No, cannot modify B.
    # Alternative: Vectorize j loop.
    # For fixed i, k: Compute outer product A[i,k] * B[k, j:j+4] -> add to E[i, j:j+4].
    # This requires loading B[k, j:j+4] (contiguous) and broadcasting A[i,k].
    # This is much better. Loop order: i, k, j (vectorized).

    # RESTART Step 1 with better loop order: i, k, j_vec.
    # We need to zero E first.
    # Let's rewrite the whole function with optimized loop nests.

    jmp .setup_step1

.done_k_E_vec:
    # Horizontal add ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi, %rax, 8) # Wait, E index is i*nj + j.
    # We are in loop i, j. Storing to E[i*nj + j].
    # Need to compute index.
    movq %rax, %r10
    imulq %r14, %r10  # i * nj
    addq %rbx, %r10   # + j
    vmovsd %xmm2, (%rdi, %r10, 8)

    incq %rbx
    jmp .loop_j_E

.done_j_E:
    incq %rax
    jmp .loop_i_E

.done_E_i:

    # ---- Step 2: Compute F = C * D (nj x nl) ----
    # F[i*nl + j] = sum_k C[i*nm + k] * D[k*nl + j]
    # Loop i (nj), k (nm), j (nl) vectorized.
    # Zero F first.
    # R14 = nj, RBP = nm, R12 = nl
    # RCX = F, R8 = C, R9 = D

    jmp .setup_step2

.setup_step1:
    # Zero E matrix (ni * nj elements)
    # RDI = E, R13 = ni, R14 = nj
    movq %r13, %rax
    imulq %r14, %rax       # ni * nj
    salq $3, %rax          # bytes
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rdi, %rsi        # dest
    cld
    # Use rep stosq? No, vmovupd loop.
    movq %rax, %rcx
    shrq $4, %rcx          # / 32 bytes (4 doubles)
    jz .step1_zero_rem
.zero_E_vec:
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    decq %rcx
    jnz .zero_E_vec
.step1_zero_rem:
    movq %rax, %rcx
    andq $31, %rcx
    shrq $3, %rcx          # remaining doubles
    jz .step1_compute
.zero_E_scalar:
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .zero_E_scalar

.step1_compute:
    # Compute E = A * B
    # Loop i (0..ni-1), k (0..nk-1), j (0..nj-1 step 4)
    # R13=ni, R15=nk, R14=nj
    # RSI=A, RDX=B, RDI=E (base)
    xorq %rax, %rax        # i
.loop_i1:
    cmpq %r13, %rax
    jge .step1_done

    xorq %rbx, %rbx        # k
.loop_k1:
    cmpq %r15, %rbx
    jge .next_i1

    # Load A[i, k] (scalar) and broadcast
    movq %rax, %r10
    imulq %r15, %r10       # i * nk
    addq %rbx, %r10        # + k
    vmovsd (%rsi, %r10, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0  # Broadcast A[i,k] to 4 lanes

    # Inner loop j vectorized (step 4)
    xorq %rcx, %rcx        # j
.loop_j1_vec:
    leaq 4(%rcx), %r10
    cmpq %r14, %r10
    jg .loop_j1_scalar_start

    # Load B[k, j:j+4] (contiguous)
    # B offset = k * nj + j
    movq %rbx, %r10
    imulq %r14, %r10       # k * nj
    addq %rcx, %r10        # + j
    vmovupd (%rdx, %r10, 8), %ymm1 # Load 4 doubles from B

    # Load E[i, j:j+4]
    movq %rax, %r10
    imulq %r14, %r10       # i * nj
    addq %rcx, %r10        # + j
    vmovupd (%rdi, %r10, 8), %ymm2 # Load E

    # FMA: E += A_ik * B_kj
    vfmadd231pd %ymm0, %ymm1, %ymm2

    # Store E
    vmovupd %ymm2, (%rdi, %r10, 8)

    addq $4, %rcx
    jmp .loop_j1_vec

.loop_j1_scalar_start:
    cmpq %r14, %rcx
    jge .next_k1

.loop_j1_scalar:
    # Scalar version for remainder j
    # E[i, j] += A[i,k] * B[k,j]
    movq %rax, %r10
    imulq %r15, %r10
    addq %rbx, %r10
    vmovsd (%rsi, %r10, 8), %xmm3 # A[i,k]

    movq %rbx, %r10
    imulq %r14, %r10
    addq %rcx, %r10
    vmovsd (%rdx, %r10, 8), %xmm4 # B[k,j]

    movq %rax, %r10
    imulq %r14, %r10
    addq %rcx, %r10
    vmovsd (%rdi, %r10, 8), %xmm5 # E[i,j]

    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm5, %xmm5
    vmovsd %xmm5, (%rdi, %r10, 8)

    incq %rcx
    cmpq %r14, %rcx
    jl .loop_j1_scalar

.next_k1:
    incq %rbx
    jmp .loop_k1

.next_i1:
    incq %rax
    jmp .loop_i1

.step1_done:

    # ---- Step 2: Compute F = C * D (nj x nl) ----
    # F[i*nl + j] = sum_k C[i*nm + k] * D[k*nl + j]
    # Loop i (0..nj-1), k (0..nm-1), j (0..nl-1 step 4)
    # R14=nj, RBP=nm, R12=nl
    # RCX=F, R8=C, R9=D

    # Zero F
    movq %r14, %rax
    imulq %r12, %rax       # nj * nl
    salq $3, %rax          # bytes
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rcx, %rdi        # F base
    movq %rax, %rbx
    shrq $4, %rbx
    jz .step2_zero_rem
.zero_F_vec:
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    decq %rbx
    jnz .zero_F_vec
.step2_zero_rem:
    movq %rax, %rbx
    andq $31, %rbx
    shrq $3, %rbx
    jz .step2_compute
.zero_F_scalar:
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rbx
    jnz .zero_F_scalar

.step2_compute:
    xorq %rax, %rax        # i (0..nj-1)
.loop_i2:
    cmpq %r14, %rax
    jge .step2_done

    xorq %rbx, %rbx        # k (0..nm-1)
.loop_k2:
    cmpq %rbp, %rbx
    jge .next_i2

    # Load C[i, k] and broadcast
    movq %rax, %r10
    imulq %rbp, %r10       # i * nm
    addq %rbx, %r10
    vmovsd (%r8, %r10, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq %rcx, %rcx        # j (0..nl-1 step 4)
.loop_j2_vec:
    leaq 4(%rcx), %r10
    cmpq %r12, %r10
    jg .loop_j2_scalar_start

    # Load D[k, j:j+4]
    movq %rbx, %r10
    imulq %r12, %r10       # k * nl
    addq %rcx, %r10
    vmovupd (%r9, %r10, 8), %ymm1

    # Load F[i, j:j+4]
    movq %rax, %r10
    imulq %r12, %r10       # i * nl
    addq %rcx, %r10
    vmovupd (%rcx, %r10, 8), %ymm2 # RCX is F base? Wait, RCX holds F base.
    # Registers: RCX = F base. RDI used for zeroing.
    # Need F base in register. Let's use RDI for F base.
    # But RDI was E base. E is done.
    movq %rcx, %rdi # F base
    vmovupd (%rdi, %r10, 8), %ymm2

    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rdi, %r10, 8)

    addq $4, %rcx
    jmp .loop_j2_vec

.loop_j2_scalar_start:
    cmpq %r12, %rcx
    jge .next_k2

.loop_j2_scalar:
    movq %rax, %r10
    imulq %rbp, %r10
    addq %rbx, %r10
    vmovsd (%r8, %r10, 8), %xmm3 # C[i,k]

    movq %rbx, %r10
    imulq %r12, %r10
    addq %rcx, %r10
    vmovsd (%r9, %r10, 8), %xmm4 # D[k,j]

    movq %rax, %r10
    imulq %r12, %r10
    addq %rcx, %r10
    vmovsd (%rdi, %r10, 8), %xmm5 # F[i,j]

    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm5, %xmm5
    vmovsd %xmm5, (%rdi, %r10, 8)

    incq %rcx
    cmpq %r12, %rcx
    jl .loop_j2_scalar

.next_k2:
    incq %rbx
    jmp .loop_k2

.next_i2:
    incq %rax
    jmp .loop_i2

.step2_done:

    # ---- Step 3: Compute G = E * F (ni x nl) ----
    # G[i*nl + j] = sum_k E[i*nj + k] * F[k*nl + j]
    # Loop i (0..ni-1), k (0..nj-1), j (0..nl-1 step 4)
    # R13=ni, R14=nj, R12=nl
    # RDI=E, R11=G, RCX=F (base in RCX)
    # F base is in RCX. E base in RDI. G base in R11.

    # Zero G
    movq %r13, %rax
    imulq %r12, %rax       # ni * nl
    salq $3, %rax          # bytes
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r11, %rdi        # G base
    movq %rax, %rbx
    shrq $4, %rbx
    jz .step3_zero_rem
.zero_G_vec:
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    decq %rbx
    jnz .zero_G_vec
.step3_zero_rem:
    movq %rax, %rbx
    andq $31, %rbx
    shrq $3, %rbx
    jz .step3_compute
.zero_G_scalar:
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rbx
    jnz .zero_G_scalar

.step3_compute:
    # RDI = G base
    # RSI = E base
    # RCX = F base
    xorq %rax, %rax        # i (0..ni-1)
.loop_i3:
    cmpq %r13, %rax
    jge .step3_done

    xorq %rbx, %rbx        # k (0..nj-1)
.loop_k3:
    cmpq %r14, %rbx
    jge .next_i3

    # Load E[i, k] broadcast
    movq %rax, %r10
    imulq %r14, %r10       # i * nj
    addq %rbx, %r10
    vmovsd (%rsi, %r10, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq %rcx, %rcx        # j (0..nl-1 step 4)
.loop_j3_vec:
    leaq 4(%rcx), %r10
    cmpq %r12, %r10
    jg .loop_j3_scalar_start

    # Load F[k, j:j+4]
    movq %rbx, %r10
    imulq %r12, %r10       # k * nl
    addq %rcx, %r10
    # F base is in... we used RCX for loop var. F base was in RCX register initially.
    # We overwrote RCX. Need F base in a callee-saved reg.
    # Let's use R8 for F base. R9 for D base (done). R8 was C base (done).
    # R8 is free. R9 free. R10, R11(G), R12(nl), R13(ni), R14(nj), R15(nk), RBP(nm).
    # Save F base to R8 before loop_i3.
    # Actually, save F base to R8 at start of step3.
    vmovupd (%r8, %r10, 8), %ymm1 # F[k, j:j+4]

    # Load G[i, j:j+4]
    movq %rax, %r10
    imulq %r12, %r10       # i * nl
    addq %rcx, %r10
    vmovupd (%rdi, %r10, 8), %ymm2 # G[i, j:j+4]

    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rdi, %r10, 8)

    addq $4, %rcx
    jmp .loop_j3_vec

.loop_j3_scalar_start:
    cmpq %r12, %rcx
    jge .next_k3

.loop_j3_scalar:
    movq %rax, %r10
    imulq %r14, %r10
    addq %rbx, %r10
    vmovsd (%rsi, %r10, 8), %xmm3 # E[i,k]

    movq %rbx, %r10
    imulq %r12, %r10
    addq %rcx, %r10
    vmovsd (%r8, %r10, 8), %xmm4 # F[k,j]

    movq %rax, %r10
    imulq %r12, %r10
    addq %rcx, %r10
    vmovsd (%rdi, %r10, 8), %xmm5 # G[i,j]

    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm5, %xmm5
    vmovsd %xmm5, (%rdi, %r10, 8)

    incq %rcx
    cmpq %r12, %rcx
    jl .loop_j3_scalar

.next_k3:
    incq %rbx
    jmp .loop_k3

.next_i3:
    incq %rax
    jmp .loop_i3

.step3_done:

    # Restore registers and return
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm3, .-mm3
