.text
.globl mm3

# void mm3(long ni, long nj, long nk, long nl, long nm,
#         double *E, const double *A, const double *B,
#         double *F, const double *C, const double *D, double *G)

mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Save sizes in callee-saved
    movq %rdi, %rbp      # ni
    movq %rsi, %rbx      # nj
    movq %rdx, %r12      # nk
    movq %rcx, %r13      # nl
    movq %r8, %r14       # nm
    movq %r9, %r15       # E

    # Stack layout after 6 pushes + sub $8:
    # 0(%rsp) = padding
    # 8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F,
    # 32(%rsp) = C, 40(%rsp) = D, 48(%rsp) = G

    # ========== 1) E = A*B (ni x nj) ==========
    # Clear E
    movq %r15, %rax          # E base
    movq %rbp, %rcx
    imulq %rbx, %rcx         # ni*nj
    xorl %r8d, %r8d
.LclrE:
    cmpq %rcx, %r8
    jge .LclrE_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r8,8)
    addq $4, %r8
    jmp .LclrE
.LclrE_done:

    xorl %r9d, %r9d          # row i
.LrowE:
    cmpq %rbp, %r9
    jge .LrowE_done

    # E row base
    movq %r15, %rdx
    movq %r9, %rcx
    imulq %rbx, %rcx
    leaq (%rdx,%rcx,8), %r10  # E[i]

    # A row base
    movq 8(%rsp), %rdx
    movq %r9, %rcx
    imulq %r12, %rcx
    leaq (%rdx,%rcx,8), %r11  # A[i]

    xorl %r8d, %r8d          # k
.LkE:
    cmpq %r12, %r8
    jge .LkE_done
    vbroadcastsd (%r11,%r8,8), %ymm0

    # B[k] row
    movq 16(%rsp), %rdx
    movq %r8, %rcx
    imulq %rbx, %rcx
    leaq (%rdx,%rcx,8), %rdi  # B[k]

    xorl %eax, %eax          # j
.LjE:
    cmpq %rbx, %rax
    jge .LjE_done
    cmpq $3, %rax
    jg .LjE_vec
    # scalar
    vmovsd (%r10,%rax,8), %xmm1
    vmovsd (%rdi,%rax,8), %xmm2
    vfmadd231sd %xmm0, %xmm2, %xmm1
    vmovsd %xmm1, (%r10,%rax,8)
    incq %rax
    jmp .LjE
.LjE_vec:
    vmovupd (%r10,%rax,8), %ymm1
    vmovupd (%rdi,%rax,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r10,%rax,8)
    addq $4, %rax
    jmp .LjE
.LjE_done:
    incq %r8
    jmp .LkE
.LkE_done:
    incq %r9
    jmp .LrowE
.LrowE_done:

    # ========== 2) F = C*D (nj x nl) ==========
    movq 24(%rsp), %rax      # F base
    movq %rbx, %rcx
    imulq %r13, %rcx         # nj*nl
    xorl %r8d, %r8d
.LclrF:
    cmpq %rcx, %r8
    jge .LclrF_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r8,8)
    addq $4, %r8
    jmp .LclrF
.LclrF_done:

    xorl %r9d, %r9d          # row i
.LrowF:
    cmpq %rbx, %r9
    jge .LrowF_done

    # F row base
    movq 24(%rsp), %rdx
    movq %r9, %rcx
    imulq %r13, %rcx
    leaq (%rdx,%rcx,8), %r10  # F[i]

    # C row base
    movq 32(%rsp), %rdx
    movq %r9, %rcx
    imulq %r14, %rcx
    leaq (%rdx,%rcx,8), %r11  # C[i]

    xorl %r8d, %r8d          # k
.LkF:
    cmpq %r14, %r8
    jge .LkF_done
    vbroadcastsd (%r11,%r8,8), %ymm0

    # D[k] row
    movq 40(%rsp), %rdx
    movq %r8, %rcx
    imulq %r13, %rcx
    leaq (%rdx,%rcx,8), %rdi  # D[k]

    xorl %eax, %eax          # j
.LjF:
    cmpq %r13, %rax
    jge .LjF_done
    cmpq $3, %rax
    jg .LjF_vec
    vmovsd (%r10,%rax,8), %xmm1
    vmovsd (%rdi,%rax,8), %xmm2
    vfmadd231sd %xmm0, %xmm2, %xmm1
    vmovsd %xmm1, (%r10,%rax,8)
    incq %rax
    jmp .LjF
.LjF_vec:
    vmovupd (%r10,%rax,8), %ymm1
    vmovupd (%rdi,%rax,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r10,%rax,8)
    addq $4, %rax
    jmp .LjF
.LjF_done:
    incq %r8
    jmp .LkF
.LkF_done:
    incq %r9
    jmp .LrowF
.LrowF_done:

    # ========== 3) G = E*F (ni x nl) ==========
    movq 48(%rsp), %rax      # G base
    movq %rbp, %rcx
    imulq %r13, %rcx         # ni*nl
    xorl %r8d, %r8d
.LclrG:
    cmpq %rcx, %r8
    jge .LclrG_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r8,8)
    addq $4, %r8
    jmp .LclrG
.LclrG_done:

    xorl %r9d, %r9d          # row i
.LrowG:
    cmpq %rbp, %r9
    jge .LrowG_done

    # G row base
    movq 48(%rsp), %rdx
    movq %r9, %rcx
    imulq %r13, %rcx
    leaq (%rdx,%rcx,8), %r10  # G[i]

    # E row base
    movq %r15, %rdx
    movq %r9, %rcx
    imulq %rbx, %rcx
    leaq (%rdx,%rcx,8), %r11  # E[i]

    xorl %r8d, %r8d          # k
.LkG:
    cmpq %rbx, %r8
    jge .LkG_done
    vbroadcastsd (%r11,%r8,8), %ymm0

    # F[k] row
    movq 24(%rsp), %rdx
    movq %r8, %rcx
    imulq %r13, %rcx
    leaq (%rdx,%rcx,8), %rdi  # F[k]

    xorl %eax, %eax          # j
.LjG:
    cmpq %r13, %rax
    jge .LjG_done
    cmpq $3, %rax
    jg .LjG_vec
    vmovsd (%r10,%rax,8), %xmm1
    vmovsd (%rdi,%rax,8), %xmm2
    vfmadd231sd %xmm0, %xmm2, %xmm1
    vmovsd %xmm1, (%r10,%rax,8)
    incq %rax
    jmp .LjG
.LjG_vec:
    vmovupd (%r10,%rax,8), %ymm1
    vmovupd (%rdi,%rax,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r10,%rax,8)
    addq $4, %rax
    jmp .LjG
.LjG_done:
    incq %r8
    jmp .LkG
.LkG_done:
    incq %r9
    jmp .LrowG
.LrowG_done:

    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
