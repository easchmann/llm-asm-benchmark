# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# SysV AMD64 arguments:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
#   stack: [rsp+8]=A [rsp+16]=B [rsp+24]=F [rsp+32]=C [rsp+40]=D [rsp+48]=G
#
# E = A*B (ni x nk)*(nk x nj) = ni x nj
# F = C*D (nj x nm)*(nm x nl) = nj x nl
# G = E*F (ni x nj)*(nj x nl) = ni x nl

.globl mm3
.text
.align 16
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # 6 pushes => 48 bytes; original stack args now at [rsp+8+48]
    movq    56(%rsp), %rax     # A
    movq    64(%rsp), %rbx     # B
    movq    72(%rsp), %rbp     # F
    movq    80(%rsp), %r12     # C
    movq    88(%rsp), %r13     # D
    movq    96(%rsp), %r14     # G

    # Reserve stack for locals: ni,nj,nk,nl,nm, A,B,E,F,C,D,G (12 * 8 = 96 bytes)
    sub     $96, %rsp
    movq    %rdi, 0(%rsp)    # ni
    movq    %rsi, 8(%rsp)    # nj
    movq    %rdx, 16(%rsp)   # nk
    movq    %rcx, 24(%rsp)   # nl
    movq    %r8,  32(%rsp)   # nm
    movq    %r9,  40(%rsp)   # E
    movq    %rax, 48(%rsp)   # A
    movq    %rbx, 56(%rsp)   # B
    movq    %rbp, 64(%rsp)   # F
    movq    %r12, 72(%rsp)   # C
    movq    %r13, 80(%rsp)   # D
    movq    %r14, 88(%rsp)   # G

    # ---------------- Step 1: E = A * B ----------------
    # dims: ni x nk  times  nk x nj  ->  ni x nj
    movq    0(%rsp), %r15      # ni
    xor     %r8, %r8           # i = 0
.s1_i_loop:
    cmp     %r15, %r8
    jge     .s1_done

    movq    8(%rsp), %r14      # nj
    # zero E row i
    movq    40(%rsp), %rax     # E
    movq    8(%rsp), %rcx      # nj
    movq    %r8, %rdx
    imulq   %rcx, %rdx         # i*nj
    leaq    (%rax, %rdx, 8), %r12   # E row pointer
    xor     %r9, %r9
.s1_zero_loop:
    cmp     %r14, %r9
    jge     .s1_zero_done
    movq    $0, (%r12, %r9, 8)
    incq    %r9
    jmp     .s1_zero_loop
.s1_zero_done:

    movq    16(%rsp), %rcx     # nk
    xor     %r11, %r11         # k = 0
.s1_k_loop:
    cmp     %rcx, %r11
    jge     .s1_i_next

    # a = A[i*nk+k]
    movq    48(%rsp), %rax     # A
    movq    %r8, %rdx
    imulq   %rcx, %rdx
    addq    %r11, %rdx
    movsd   (%rax, %rdx, 8), %xmm0
    movddup %xmm0, %xmm0       # broadcast a into both lanes

    # B row pointer: B + k*nj
    movq    56(%rsp), %rbx     # B
    movq    %r11, %rdx
    imulq   %r14, %rdx         # k*nj  (nj in r14)
    leaq    (%rbx, %rdx, 8), %r13

    movq    %r14, %r9          # nj
    xor     %rdx, %rdx         # j = 0
    # vectorized by 4 using AVX
    movq    %r9, %rsi
    andq    $-4, %rsi          # nj rounded down to mult of 4
    vbroadcastsd %xmm0, %ymm1  # a broadcast to 4 doubles (xmm0 low element used)

.s1_j_vec:
    cmp     %rsi, %rdx
    jge     .s1_j_tail
    vmovupd (%r13, %rdx, 8), %ymm2      # B[k, j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3
    vmovupd (%r12, %rdx, 8), %ymm4      # E[i, j..j+3]
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r12, %rdx, 8)
    addq    $4, %rdx
    jmp     .s1_j_vec
.s1_j_tail:
    cmp     %r9, %rdx
    jge     .s1_k_next
    movsd   (%r13, %rdx, 8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%r12, %rdx, 8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r12, %rdx, 8)
    incq    %rdx
    jmp     .s1_j_tail
.s1_k_next:
    incq    %r11
    jmp     .s1_k_loop

.s1_i_next:
    incq    %r8
    jmp     .s1_i_loop
.s1_done:

    # ---------------- Step 2: F = C * D ----------------
    # dims: nj x nm times nm x nl -> nj x nl
    movq    8(%rsp), %r15       # nj
    xor     %r8, %r8            # i = 0 (row index into C/F, 0..nj-1)
.s2_i_loop:
    cmp     %r15, %r8
    jge     .s2_done

    movq    24(%rsp), %r14      # nl
    movq    72(%rsp)... 

    # F row pointer
    movq    64(%rsp), %rax      # F
    movq    24(%rsp), %rcx      # nl
    movq    %r8, %rdx
    imulq   %rcx, %rdx
    leaq    (%rax, %rdx, 8), %r12   # F row pointer

    xor     %r9, %r9
.s2_zero_loop:
    cmp     %r14, %r9
    jge     .s2_zero_done
    movq    $0, (%r12, %r9, 8)
    incq    %r9
    jmp     .s2_zero_loop
.s2_zero_done:

    movq    32(%rsp), %rcx      # nm
    xor     %r11, %r11          # k = 0 (index into nm dim)
.s2_k_loop:
    cmp     %rcx, %r11
    jge     .s2_i_next

    movq    72(%rsp), %rax      # C
    movq    %r8, %rdx
    imulq   %rcx, %rdx
    addq    %r11, %rdx
    movsd   (%rax, %rdx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm1

    movq    80(%rsp), %rbx      # D
    movq    %r11, %rdx
    imulq   %r14, %rdx          # k*nl
    leaq    (%rbx, %rdx, 8), %r13

    movq    %r14, %r9
    xor     %rdx, %rdx
    movq    %r9, %rsi
    andq    $-4, %rsi

.s2_j_vec:
    cmp     %rsi, %rdx
    jge     .s2_j_tail
    vmovupd (%r13, %rdx, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vmovupd (%r12, %rdx, 8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r12, %rdx, 8)
    addq    $4, %rdx
    jmp     .s2_j_vec
.s2_j_tail:
    cmp     %r9, %rdx
    jge     .s2_k_next
    movsd   (%r13, %rdx, 8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%r12, %rdx, 8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r12, %rdx, 8)
    incq    %rdx
    jmp     .s2_j_tail
.s2_k_next:
    incq    %r11
    jmp     .s2_k_loop

.s2_i_next:
    incq    %r8
    jmp     .s2_i_loop
.s2_done:

    # ---------------- Step 3: G = E * F ----------------
    # dims: ni x nj times nj x nl -> ni x nl
    movq    0(%rsp), %r15       # ni
    xor     %r8, %r8
.s3_i_loop:
    cmp     %r15, %r8
    jge     .s3_done

    movq    24(%rsp), %r14      # nl
    movq    88(%rsp), %rax      # G
    movq    %r8, %rdx
    imulq   %r14, %rdx
    leaq    (%rax, %rdx, 8), %r12   # G row pointer

    xor     %r9, %r9
.s3_zero_loop:
    cmp     %r14, %r9
    jge     .s3_zero_done
    movq    $0, (%r12, %r9, 8)
    incq    %r9
    jmp     .s3_zero_loop
.s3_zero_done:

    movq    8(%rsp), %rcx       # nj
    xor     %r11, %r11
.s3_k_loop:
    cmp     %rcx, %r11
    jge     .s3_i_next

    movq    40(%rsp), %rax      # E
    movq    %r8, %rdx
    imulq   %rcx, %rdx
    addq    %r11, %rdx
    movsd   (%rax, %rdx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm1

    movq    64(%rsp), %rbx      # F
    movq    %r11, %rdx
    imulq   %r14, %rdx          # k*nl
    leaq    (%rbx, %rdx, 8), %r13

    movq    %r14, %r9
    xor     %rdx, %rdx
    movq    %r9, %rsi
    andq    $-4, %rsi

.s3_j_vec:
    cmp     %rsi, %rdx
    jge     .s3_j_tail
    vmovupd (%r13, %rdx, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vmovupd (%r12, %rdx, 8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r12, %rdx, 8)
    addq    $4, %rdx
    jmp     .s3_j_vec
.s3_j_tail:
    cmp     %r9, %rdx
    jge     .s3_k_next
    movsd   (%r13, %rdx, 8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%r12, %rdx, 8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r12, %rdx, 8)
    incq    %rdx
    jmp     .s3_j_tail
.s3_k_next:
    incq    %r11
    jmp     .s3_k_loop

.s3_i_next:
    incq    %r8
    jmp     .s3_i_loop
.s3_done:

    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
