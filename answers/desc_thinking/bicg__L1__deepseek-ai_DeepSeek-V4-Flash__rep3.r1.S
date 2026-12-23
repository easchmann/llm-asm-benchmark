    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   (stack) = r

bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save arguments in callee-saved registers
    mov     %rdi, %r12          # m
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # s
    mov     %r8,  %rbx          # q
    mov     %r9,  %rbp          # p (note: use rbp for p since r9 may be clobbered)
    mov     48(%rsp), %r8       # r (stack arg: 8(rbp) but adjusted for pushes)

    # Fix r stack location: 
    # Original stack: return addr (8), saved rbp (8), saved regs (5*8=40)
    # So r is at rsp+8 + 7*8 = rsp+64 = 16(%rbp) but after pushes it's more complex
    # Let's just reload from original position relative to rbp
    mov     16(%rbp), %r8       # r is at original rbp+16 (after return addr and saved rbp)

    # Step 1: set s[0..m-1] to 0 (scalar loop for safety)
    xor     %eax, %eax
    test    %r12, %r12
    jle     .Lskip_s_zero
    mov     %r15, %rdi
    xor     %esi, %esi
    mov     %r12, %rdx
    # Clear with scalar stores
.Lzero_loop:
    movsd   %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rdx
    jnz     .Lzero_loop
.Lskip_s_zero:

    # Restore p pointer (we used rbp as scratch for p, but now need rbp back for stack frame)
    mov     %rbp, %r9           # p is in rbp (saved earlier)
    # Now rbp is restored as frame pointer
    mov     %rsp, %rbp

    # Loop over rows i = 0 .. n-1
    xor     %r10d, %r10d        # i = 0
.Lrow_loop:
    cmp     %r13, %r10
    jge     .Ldone

    # Compute q[i] = sum_j A[i*m + j] * p[j]
    xorpd   %xmm0, %xmm0
    xor     %r11d, %r11d        # j = 0
    # row_base = A + i*m
    mov     %r10, %rax
    imul    %r12, %rax
    lea     (%r14,%rax,8), %rsi # row pointer in rsi

.Lp_loop:
    cmp     %r12, %r11
    jge     .Lp_done
    movsd   (%rsi,%r11,8), %xmm1    # A[i][j]
    mulsd   (%r9,%r11,8), %xmm1     # * p[j]
    addsd   %xmm1, %xmm0
    inc     %r11
    jmp     .Lp_loop
.Lp_done:
    movsd   %xmm0, (%rbx,%r10,8)   # q[i] = sum

    # Now update s[j] += r[i] * A[i][j] for each j
    movsd   (%r8,%r10,8), %xmm2    # r[i]
    xor     %r11d, %r11d           # j = 0
.Ls_loop:
    cmp     %r12, %r11
    jge     .Ls_done
    movsd   (%rsi,%r11,8), %xmm3   # A[i][j]
    mulsd   %xmm2, %xmm3           # r[i] * A[i][j]
    movsd   (%r15,%r11,8), %xmm4   # s[j]
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r15,%r11,8)
    inc     %r11
    jmp     .Ls_loop
.Ls_done:

    inc     %r10
    jmp     .Lrow_loop

.Ldone:
    # restore callee-saved
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size bicg, .-bicg
