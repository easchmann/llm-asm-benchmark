.globl mm3
.text

# void mm3(
#   long ni,      // %rdi
#   long nj,      // %rsi
#   long nk,      // %rdx
#   long nl,      // %rcx
#   long nm,      // %r8
#   double *E,    // %r9
#   const double *A, // 8(%rsp)
#   const double *B, // 16(%rsp)
#   double *F,    // 24(%rsp)
#   const double *C, // 32(%rsp)
#   const double *D, // 40(%rsp)
#   double *G     // 48(%rsp)
# )

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $104, %rsp    # need space for -96(%rbp) plus alignment

    # Store all arguments for later use
    mov %rdi, -8(%rbp)      # ni
    mov %rsi, -16(%rbp)     # nj
    mov %rdx, -24(%rbp)     # nk
    mov %rcx, -32(%rbp)     # nl
    mov %r8, -40(%rbp)      # nm
    mov %r9, -48(%rbp)      # E

    # Load stack arguments
    mov 16(%rbp), %rax      # A (since we pushed rbp, rbx, r12, r13, r14, r15 = 6*8 = 48 bytes, plus saved rbp = 8, total 56, so 8+56=64? Actually let's check: argument at 8(%rsp) would be at 16(%rbp) because we pushed 6 registers + rbp = 7*8=56, plus the original 8 = 64, so 8+64=72? No, let's recalc properly.)
    # Actually after push %rbp, rsp points to saved rbp. Then we push rbx, r12, r13, r14, r15 => 5 more pushes => total 6 pushes (rbp+5=6) => 48 bytes. So rsp = original_rsp - 48. The first stack arg is at original_rsp+8, which is now at rsp+48+8 = rsp+56. Since rbp = rsp at entry after push rbp? Wait, the standard prologue is:
    # push %rbp ; mov %rsp, %rbp ; then push others. After that, rbp points to saved rbp, so the first stack arg is at 16(%rbp) because: original rsp = R, push rbp => rsp=R-8, rbp=R-8. Then push 5 more => rsp=R-48. Now arg at R+8 = (R-8)+16 = rbp+16. Yes, 16(%rbp) is correct.
    mov 16(%rbp), %rax      # A
    mov %rax, -56(%rbp)
    mov 24(%rbp), %rax      # B
    mov %rax, -64(%rbp)
    mov 32(%rbp), %rax      # F
    mov %rax, -72(%rbp)
    mov 40(%rbp), %rax      # C
    mov %rax, -80(%rbp)
    mov 48(%rbp), %rax      # D
    mov %rax, -88(%rbp)
    mov 56(%rbp), %rax      # G
    mov %rax, -96(%rbp)

    # === Step 1: Compute E = A * B  (ni x nj)
    mov -8(%rbp), %rdi      # ni
    mov -16(%rbp), %rsi     # nj
    mov -24(%rbp), %rdx     # nk

    xor %rbx, %rbx          # i = 0
.L_E_i:
    cmp %rdi, %rbx
    jge .L_E_done
    xor %rcx, %rcx          # j = 0
.L_E_j:
    cmp %rsi, %rcx
    jge .L_E_j_done

    # Initialize accumulator to 0
    mov -48(%rbp), %r10     # E
    mov %rbx, %rax
    imul %rsi, %rax         # i * nj
    add %rcx, %rax
    lea (%r10,%rax,8), %r11 # address of E[i][j]
    movq $0, (%r11)

    xor %r8, %r8            # k = 0
.L_E_k:
    cmp %rdx, %r8
    jge .L_E_k_done

    # E[i][j] += A[i][k] * B[k][j]
    mov -56(%rbp), %r9      # A
    mov %rbx, %rax
    imul %rdx, %rax         # i * nk
    add %r8, %rax
    lea (%r9,%rax,8), %r12  # &A[i][k]
    movsd (%r12), %xmm0

    mov -64(%rbp), %r9      # B
    mov %r8, %rax
    imul %rsi, %rax         # k * nj
    add %rcx, %rax
    lea (%r9,%rax,8), %r12  # &B[k][j]
    movsd (%r12), %xmm1

    mulsd %xmm1, %xmm0
    movsd (%r11), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11)

    inc %r8
    jmp .L_E_k
.L_E_k_done:
    inc %rcx
    jmp .L_E_j
.L_E_j_done:
    inc %rbx
    jmp .L_E_i
.L_E_done:

    # === Step 2: Compute F = C * D  (nj x nl)
    mov -16(%rbp), %rdi     # nj
    mov -32(%rbp), %rsi     # nl
    mov -40(%rbp), %rdx     # nm

    xor %rbx, %rbx          # i = 0
.L_F_i:
    cmp %rdi, %rbx
    jge .L_F_done
    xor %rcx, %rcx          # j = 0
.L_F_j:
    cmp %rsi, %rcx
    jge .L_F_j_done

    # Initialize accumulator to 0
    mov -72(%rbp), %r10     # F
    mov %rbx, %rax
    imul %rsi, %rax         # i * nl
    add %rcx, %rax
    lea (%r10,%rax,8), %r11 # address of F[i][j]
    movq $0, (%r11)

    xor %r8, %r8            # k = 0
.L_F_k:
    cmp %rdx, %r8
    jge .L_F_k_done

    # F[i][j] += C[i][k] * D[k][j]
    mov -80(%rbp), %r9      # C
    mov %rbx, %rax
    imul %rdx, %rax         # i * nm
    add %r8, %rax
    lea (%r9,%rax,8), %r12  # &C[i][k]
    movsd (%r12), %xmm0

    mov -88(%rbp), %r9      # D
    mov %r8, %rax
    imul %rsi, %rax         # k * nl
    add %rcx, %rax
    lea (%r9,%rax,8), %r12  # &D[k][j]
    movsd (%r12), %xmm1

    mulsd %xmm1, %xmm0
    movsd (%r11), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11)

    inc %r8
    jmp .L_F_k
.L_F_k_done:
    inc %rcx
    jmp .L_F_j
.L_F_j_done:
    inc %rbx
    jmp .L_F_i
.L_F_done:

    # === Step 3: Compute G = E * F  (ni x nl)
    mov -8(%rbp), %rdi      # ni
    mov -32(%rbp), %rsi     # nl
    mov -16(%rbp), %rdx     # nj

    xor %rbx, %rbx          # i = 0
.L_G_i:
    cmp %rdi, %rbx
    jge .L_G_done
    xor %rcx, %rcx          # j = 0
.L_G_j:
    cmp %rsi, %rcx
    jge .L_G_j_done

    # Initialize accumulator to 0
    mov -96(%rbp), %r10     # G
    mov %rbx, %rax
    imul %rsi, %rax         # i * nl
    add %rcx, %rax
    lea (%r10,%rax,8), %r11 # address of G[i][j]
    movq $0, (%r11)

    xor %r8, %r8            # k = 0
.L_G_k:
    cmp %rdx, %r8
    jge .L_G_k_done

    # G[i][j] += E[i][k] * F[k][j]
    mov -48(%rbp), %r9      # E
    mov %rbx, %rax
    imul %rdx, %rax         # i * nj
    add %r8, %rax
    lea (%r9,%rax,8), %r12  # &E[i][k]
    movsd (%r12), %xmm0

    mov -72(%rbp), %r9      # F
    mov %r8, %rax
    imul %rsi, %rax         # k * nl
    add %rcx, %rax
    lea (%r9,%rax,8), %r12  # &F[k][j]
    movsd (%r12), %xmm1

    mulsd %xmm1, %xmm0
    movsd (%r11), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11)

    inc %r8
    jmp .L_G_k
.L_G_k_done:
    inc %rcx
    jmp .L_G_j
.L_G_j_done:
    inc %rbx
    jmp .L_G_i
.L_G_done:

    # Restore registers and return
    add $104, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
