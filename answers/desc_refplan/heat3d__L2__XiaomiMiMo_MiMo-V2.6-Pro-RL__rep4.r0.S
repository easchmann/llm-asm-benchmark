# heat3d: explicit 3-D heat–equation stencil
#    void heat3d(long tsteps, long n, double *A, double *B)
#
# System V x86-64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Element (i,j,k) lives at offset 8 * ((i*n + j)*n + k), last index fastest.
# Every full time step is done as two half-steps:  A -> B, then B -> A.
#
# Register map
#   rdi  remaining half-steps (2*tsteps at entry)
#   rsi  n                       rdx  source array base
#   rcx  destination array base  r15  8*n*n (one i-plane, in bytes)
#   r8   i, r9 j, r10 k
#   rax  source line (i,j,0)     r14  destination line (i,j,0)
#   rbx  source line (i-1,j,0)   rbp  source line (i+1,j,0)
#   r12  source line (i,j-1,0)   r13  source line (i,j+1,0)
#   r11  free scratch (k limit / 8*n)
#   ymm15 = 0.125 broadcast, ymm0..10 scalar/vector working set
#
# Stack locals:  0(%rsp)=8*n, 8(%rsp)=n-1, 16(%rsp)=1+((n-2)&-4)

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp

        # ---- locals -------------------------------------------------
        leaq    (,%rsi,8), %rax
        movq    %rax, 0(%rsp)           # 8*n
        leaq    -1(%rsi), %rax
        movq    %rax, 8(%rsp)           # n-1  (end of interior range)
        leaq    -2(%rsi), %rax          # n-2
        andq    $-4, %rax               # (n-2) & -4
        incq    %rax
        movq    %rax, 16(%rsp)          # 1 + ((n-2) & -4) = vector k end

        movq    %rsi, %rax
        imulq   %rsi, %rax
        salq    $3, %rax
        movq    %rax, %r15              # 8*n*n

        vbroadcastsd .LC0(%rip), %ymm15 # 0.125

        addq    %rdi, %rdi              # tsteps -> 2*tsteps half-steps

# ----------------------------------------------------------------------
half_loop:
        leaq    (%rdx,%r15), %rax
        addq    0(%rsp), %rax           # source line (1,1,0)

        movq    $1, %r8                 # i = 1
i_loop:
        cmpq    8(%rsp), %r8            # i >= n-1 ?
        jae     half_done
        movq    $1, %r9                 # j = 1

j_loop:
        cmpq    8(%rsp), %r9            # j >= n-1 ?
        jae     i_next

        # six line pointers for this (i,j)
        leaq    (%rax,%r15), %rbp       # (i+1,j,0)
        movq    %rax, %rbx
        subq    %r15, %rbx              # (i-1,j,0)
        movq    0(%rsp), %r11           # 8*n
        leaq    (%rax,%r11), %r13       # (i,j+1,0)
        negq    %r11
        leaq    (%rax,%r11), %r12       # (i,j-1,0)
        movq    %rax, %r14              # dest line (i,j,0)
        subq    %rdx, %r14
        addq    %rcx, %r14

        # ---- vector part over k ------------------------------------
        movq    16(%rsp), %r11          # 1 + ((n-2) & -4)
        movq    $1, %r10                # k = 1
        cmpq    %r11, %r10
        jae     scalar_k

vector_k:
        vmovupd (%rax,%r10,8), %ymm0     # c    (k .. k+3)
        vmovupd -8(%rax,%r10,8), %ymm1   # k-1
        vmovupd  8(%rax,%r10,8), %ymm2   # k+1
        vmovupd (%rbx,%r10,8), %ymm3     # i-1
        vmovupd (%rbp,%r10,8), %ymm4     # i+1
        vmovupd (%r12,%r10,8), %ymm5     # j-1
        vmovupd (%r13,%r10,8), %ymm6     # j+1

        vaddpd  %ymm0, %ymm0, %ymm7      # 2*c
        vsubpd  %ymm7, %ymm4, %ymm8
        vaddpd  %ymm3, %ymm8, %ymm8      # d_i
        vsubpd  %ymm7, %ymm6, %ymm9
        vaddpd  %ymm5, %ymm9, %ymm9      # d_j
        vsubpd  %ymm7, %ymm2, %ymm10
        vaddpd  %ymm1, %ymm10, %ymm10    # d_k
        vaddpd  %ymm8, %ymm9, %ymm8      # d_i + d_j
        vaddpd  %ymm10, %ymm8, %ymm8     # d_i + d_j + d_k
        vmulpd  %ymm15, %ymm8, %ymm8     # 0.125 * (...)
        vaddpd  %ymm0, %ymm8, %ymm8      # + c
        vmovupd %ymm8, (%r14,%r10,8)

        addq    $4, %r10
        cmpq    %r11, %r10
        jb      vector_k

        # ---- scalar tail over k ------------------------------------
scalar_k:
        movq    8(%rsp), %r11           # n-1
scalar_loop:
        cmpq    %r11, %r10              # k >= n-1 ?
        jae     k_done

        vmovsd  (%rax,%r10,8), %xmm0     # c
        vmovsd  -8(%rax,%r10,8), %xmm1   # k-1
        vmovsd  8(%rax,%r10,8), %xmm2    # k+1
        vmovsd  (%rbx,%r10,8), %xmm3     # i-1
        vmovsd  (%rbp,%r10,8), %xmm4     # i+1
        vmovsd  (%r12,%r10,8), %xmm5     # j-1
        vmovsd  (%r13,%r10,8), %xmm6     # j+1

        vaddsd  %xmm0, %xmm0, %xmm7      # 2*c
        vsubsd  %xmm7, %xmm4, %xmm8
        vaddsd  %xmm3, %xmm8, %xmm8      # d_i
        vsubsd  %xmm7, %xmm6, %xmm9
        vaddsd  %xmm5, %xmm9, %xmm9      # d_j
        vsubsd  %xmm7, %xmm2, %xmm10
        vaddsd  %xmm1, %xmm10, %xmm10    # d_k
        vaddsd  %xmm8, %xmm9, %xmm8      # d_i + d_j
        vaddsd  %xmm10, %xmm8, %xmm8
        vmulsd  %xmm15, %xmm8, %xmm8     # 0.125 * (...)
        vaddsd  %xmm0, %xmm8, %xmm8      # + c
        vmovsd  %xmm8, (%r14,%r10,8)

        incq    %r10
        jmp     scalar_loop

        # ---- advance to next j -------------------------------------
k_done:
        addq    0(%rsp), %rax           # source line (i,j+1,0)
        incq    %r9
        jmp     j_loop

        # ---- advance to next i -------------------------------------
i_next:
        movq    0(%rsp), %r11           # 8*n
        addq    %r11, %rax
        addq    %r11, %rax              # source line (i+1,1,0)
        incq    %r8
        jmp     i_loop

        # ---- end of one half-step: swap source and destination ------
half_done:
        movq    %rdx, %rax
        movq    %rcx, %rdx
        movq    %rax, %rcx
        decq    %rdi
        jnz     half_loop

        vzeroupper
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   heat3d, .-heat3d

        .section .rodata
        .align 32
.LC0:
        .double 0.125
