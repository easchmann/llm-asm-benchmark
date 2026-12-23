.globl bicg
.text

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#  rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
#  r at [rsp+8] after entry (with return addr at [rsp])

bicg:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # allocate one local slot for r

    # Move arguments to callee-saved
    movq %rdi, %rbx          # m
    movq %rsi, %rbp          # n
    movq %rdx, %r12          # A
    movq %rcx, %r13          # s
    movq %r8,  %r14          # q
    movq %r9,  %r15          # p
    movq 64(%rsp), %rax      # r pointer (after 6 pushes + sub 8)
    movq %rax, (%rsp)        # save r locally

    # ------------------------------------------------------------
    # 1) Zero s[0..m-1]
    # ------------------------------------------------------------
    xorl %edx, %edx          # i = 0
.Lzero_s:
    cmpq %rbx, %rdx
    jge .Lzero_done
    movq $0, (%r13,%rdx,8)
    incq %rdx
    jmp .Lzero_s
.Lzero_done:

    # ------------------------------------------------------------
    # 2) Compute q[j] = sum_i A[j*m+i] * p[i]
    #    Outer: j = 0..n-1
    # ------------------------------------------------------------
    xorq %r10, %r10          # j = 0
.Lq_outer:
    cmpq %rbp, %r10
    jge .Lq_done

    # zero vector accumulator ymm0 and scalar accumulator xmm4
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm4, %xmm4, %xmm4   # scalar accumulator for remainder

    # row pointer = A + j*m
    movq %r10, %rax
    imulq %rbx, %rax         # j*m
    shlq $3, %rax            # *8 bytes
    addq %r12, %rax          # A_row
    movq %rax, %rsi          # rsi = A_row

    # m_main = m - (m%4)
    movq %rbx, %rcx          # m
    movq %rbx, %rdi
    andq $3, %rdi            # m % 4
    subq %rdi, %rcx          # rcx = m_main

    xorq %r11, %r11          # i = 0

    # vector loop
.Lq_vec:
    cmpq %rcx, %r11
    jge .Lq_rem
    vmovupd (%rsi,%r11,8), %ymm2
    vmovupd (%r15,%r11,8), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm0
    addq $4, %r11
    jmp .Lq_vec

.Lq_rem:
    # scalar remainder
.Lq_rem_loop:
    cmpq %rbx, %r11
    jge .Lq_store
    movsd (%rsi,%r11,8), %xmm2
    movsd (%r15,%r11,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm4      # accumulate in xmm4
    incq %r11
    jmp .Lq_rem_loop

.Lq_store:
    # horizontal sum of ymm0 into xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0   # add low+high 128 bits
  
    # now xmm0 has 2 doubles: [d0,d1]
    vmovapd %xmm0, %xmm1
    vshufpd $1, %xmm0, %xmm0, %xmm0   # swap: [d1,d0]
    vaddsd %xmm1, %xmm0, %xmm0        # d0+d1 in low
  
    # add scalar remainder accumulator
    addsd %xmm4, %xmm0
    movsd %xmm0, (%r14,%r10,8)

    incq %r10
    jmp .Lq_outer
.Lq_done:

    # ------------------------------------------------------------
    # 3) Compute s[i] = sum_j A[j*m+i] * r[j]
    #    Outer j=0..n-1
    # ------------------------------------------------------------
    xorq %r10, %r10          # j = 0
.Ls_outer:
    cmpq %rbp, %r10
    jge .Ls_done

    # load r[j]
    movq (%rsp), %rax        # r
    movsd (%rax,%r10,8), %xmm1
    vbroadcastsd %xmm1, %ymm1  # broadcast to 4 lanes

    # A_row = A + j*m
    movq %r10, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r12, %rax          # rsi = A_row

    movq %rax, %rsi

    # m_main
    movq %rbx, %rcx
    movq %rbx, %rdi
    andq $3, %rdi
    subq %rdi, %rcx

    xorq %r11, %r11          # i

.Ls_vec:
    cmpq %rcx, %r11
    jge .Ls_rem
    vmovupd (%rsi,%r11,8), %ymm2          # a_vec
    vmovupd (%r13,%r11,8), %ymm3          # s_vec old
    vfmadd231pd %ymm2, %ymm1, %ymm3       # s_new = s_old + a*rj
    vmovupd %ymm3, (%r13,%r11,8)
    addq $4, %r11
    jmp .Ls_vec

.Ls_rem:
.Ls_rem_loop:
    cmpq %rbx, %r11
    jge .Ls_next_j
    movsd (%rsi,%r11,8), %xmm2
    movsd (%r13,%r11,8), %xmm3
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r13,%r11,8)
    incq %r11
    jmp .Ls_rem_loop

.Ls_next_j:
    incq %r10
    jmp .Ls_outer
.Ls_done:

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
