# mm3: E = A*B, F = C*D, G = E*F
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Incoming registers: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# Incoming stack (at entry, before any push): 8(%rsp)=A, 16(%rsp)=B,
#   24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G
#
# Local stack layout (all relative to %rsp after prologue), 8 bytes each:
#   0  = ni
#   8  = nj
#   16 = nk
#   24 = nl
#   32 = nm
#   40 = E
#   48 = A
#   56 = B
#   64 = F
#   72 = C
#   80 = D
#   88 = G

    .globl mm3
    .text
mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    sub $96, %rsp

    # store register-passed arguments into local slots
    mov %rdi, 0(%rsp)      # ni
    mov %rsi, 8(%rsp)      # nj
    mov %rdx, 16(%rsp)     # nk
    mov %rcx, 24(%rsp)     # nl
    mov %r8,  32(%rsp)     # nm
    mov %r9,  40(%rsp)     # E

    # fetch stack-passed arguments (offsets account for 6 pushes + sub $96)
    mov 152(%rsp), %rax
    mov %rax, 48(%rsp)     # A
    mov 160(%rsp), %rax
    mov %rax, 56(%rsp)     # B
    mov 168(%rsp), %rax
    mov %rax, 64(%rsp)     # F
    mov 176(%rsp), %rax
    mov %rax, 72(%rsp)     # C
    mov 184(%rsp), %rax
    mov %rax, 80(%rsp)     # D
    mov 192(%rsp), %rax
    mov %rax, 88(%rsp)     # G

    #############################################
    # Phase 1: E = A * B
    #   rows = ni, cols = nj, inner = nk
    #############################################
    mov 0(%rsp), %r12      # ni  (rows)
    mov 8(%rsp), %r13      # nj  (cols)
    mov 16(%rsp), %r14     # nk  (inner)
    mov 48(%rsp), %r15     # A
    mov 56(%rsp), %rbx     # B
    mov 40(%rsp), %rbp     # E

    xor %rsi, %rsi         # i = 0
p1_i_loop:
    cmp %r12, %rsi
    jge p1_i_done
    xor %rdi, %rdi         # j = 0
p1_j_loop:
    cmp %r13, %rdi
    jge p1_j_done
    pxor %xmm0, %xmm0
    xor %rcx, %rcx         # k = 0
p1_k_loop:
    cmp %r14, %rcx
    jge p1_k_done
    mov %rsi, %rax
    imul %r14, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm1
    mov %rcx, %rdx
    imul %r13, %rdx
    add %rdi, %rdx
    movsd (%rbx,%rdx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp p1_k_loop
p1_k_done:
    mov %rsi, %rax
    imul %r13, %rax
    add %rdi, %rax
    movsd %xmm0, (%rbp,%rax,8)
    inc %rdi
    jmp p1_j_loop
p1_j_done:
    inc %rsi
    jmp p1_i_loop
p1_i_done:

    #############################################
    # Phase 2: F = C * D
    #   rows = nj, cols = nl, inner = nm
    #############################################
    mov 8(%rsp), %r12       # nj  (rows)
    mov 24(%rsp), %r13      # nl  (cols)
    mov 32(%rsp), %r14      # nm  (inner)
    mov 72(%rsp), %r15      # C
    mov 80(%rsp), %rbx      # D
    mov 64(%rsp), %rbp      # F

    xor %rsi, %rsi
p2_i_loop:
    cmp %r12, %rsi
    jge p2_i_done
    xor %rdi, %rdi
p2_j_loop:
    cmp %r13, %rdi
    jge p2_j_done
    pxor %xmm0, %xmm0
    xor %rcx, %rcx
p2_k_loop:
    cmp %r14, %rcx
    jge p2_k_done
    mov %rsi, %rax
    imul %r14, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm1
    mov %rcx, %rdx
    imul %r13, %rdx
    add %rdi, %rdx
    movsd (%rbx,%rdx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp p2_k_loop
p2_k_done:
    mov %rsi, %rax
    imul %r13, %rax
    add %rdi, %rax
    movsd %xmm0, (%rbp,%rax,8)
    inc %rdi
    jmp p2_j_loop
p2_j_done:
    inc %rsi
    jmp p2_i_loop
p2_i_done:

    #############################################
    # Phase 3: G = E * F
    #   rows = ni, cols = nl, inner = nj
    #############################################
    mov 0(%rsp), %r12        # ni  (rows)
    mov 24(%rsp), %r13       # nl  (cols)
    mov 8(%rsp), %r14        # nj  (inner)
    mov 40(%rsp), %r15       # E
    mov 64(%rsp), %rbx       # F
    mov 88(%rsp), %rbp       # G

    xor %rsi, %rsi
p3_i_loop:
    cmp %r12, %rsi
    jge p3_i_done
    xor %rdi, %rdi
p3_j_loop:
    cmp %r13, %rdi
    jge p3_j_done
    pxor %xmm0, %xmm0
    xor %rcx, %rcx
p3_k_loop:
    cmp %r14, %rcx
    jge p3_k_done
    mov %rsi, %rax
    imul %r14, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm1
    mov %rcx, %rdx
    imul %r13, %rdx
    add %rdi, %rdx
    movsd (%rbx,%rdx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp p3_k_loop
p3_k_done:
    mov %rsi, %rax
    imul %r13, %rax
    add %rdi, %rax
    movsd %xmm0, (%rbp,%rax,8)
    inc %rdi
    jmp p3_j_loop
p3_j_done:
    inc %rsi
    jmp p3_i_loop
p3_i_done:

    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
