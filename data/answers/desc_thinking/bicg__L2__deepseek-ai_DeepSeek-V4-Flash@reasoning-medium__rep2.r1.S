/* bicg.S - x86-64 assembly implementation of bicg()
   Computes:
     s = A^T r   (s length m)
     q = A p     (q length n)
   A is n x m row-major.
*/

    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# Arguments: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r=(rsp+8)

bicg:
    push    %rbx
    push    %rbp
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
    mov     %r9,  %rbp          # p
    mov     56(%rsp), %r11      # r (after 6 pushes: 8+48=56)

    # Zero the s vector (output only)
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %esi, %esi          # offset = 0 (must be set before vector loop)
    mov     %r12, %rdx          # m
    mov     %r15, %rdi          # s pointer
    mov     %rdx, %rcx          # m
    shr     $2, %rcx            # number of 4-element chunks
    test    %rcx, %rcx
    jz      zero_s_tail
zero_s_loop:
    vmovupd %ymm0, (%rdi,%rsi,8)
    add     $4, %rsi
    dec     %rcx
    jnz     zero_s_loop
zero_s_tail:
    mov     %rdx, %rcx
    and     $3, %rcx
    test    %rcx, %rcx
    jz      zero_s_done
zero_s_tail_loop:
    movq    $0, (%rdi,%rsi,8)
    inc     %rsi
    dec     %rcx
    jnz     zero_s_tail_loop
zero_s_done:

    # Main loop over rows i = 0 .. n-1
    xor     %edi, %edi          # i = 0
row_loop:
    cmp     %r13, %rdi          # i == n?
    jge     done

    # row_start = A + i*m (in bytes)
    mov     %rdi, %rax
    imul    %r12, %rax          # i*m
    shl     $3, %rax            # *8
    add     %r14, %rax
    mov     %rax, %r10          # row pointer

    # Zero q accumulator (vector)
    vxorpd  %ymm1, %ymm1, %ymm1

    # column index j = 0
    xor     %esi, %esi

    # Vector part: for (j = 0; j+4 <= m; j += 4)
    mov     %r12, %rdx
    sub     %rsi, %rdx          # remaining = m - j
    shr     $2, %rdx            # number of full 4-element chunks
    test    %rdx, %rdx
    jz      row_tail

    # Broadcast r[i] once for the whole row
    vbroadcastsd (%r11,%rdi,8), %ymm5

row_vec_loop:
    vmovupd (%r10,%rsi,8), %ymm2    # A[i][j:j+3]
    vmovupd (%rbp,%rsi,8), %ymm3    # p[j:j+3]
    vmulpd  %ymm2, %ymm3, %ymm4     # A*p
    vaddpd  %ymm1, %ymm4, %ymm1     # q_accum += A*p

    vmovupd (%r15,%rsi,8), %ymm4    # s[j:j+3]
    vmulpd  %ymm2, %ymm5, %ymm2     # A*r[i]
    vaddpd  %ymm4, %ymm2, %ymm4     # s + A*r[i]
    vmovupd %ymm4, (%r15,%rsi,8)    # store back

    add     $4, %rsi
    dec     %rdx
    jnz     row_vec_loop

row_tail:
    # Initialize scalar tail accumulator for q
    vxorpd  %xmm6, %xmm6, %xmm6

    # Remaining elements: m - j
    mov     %r12, %rdx
    sub     %rsi, %rdx
    test    %rdx, %rdx
    jz      row_reduce

    # Load scalar r[i] for the tail
    vmovsd  (%r11,%rdi,8), %xmm5

row_tail_loop:
    vmovsd  (%r10,%rsi,8), %xmm0    # A[i][j]
    vmovsd  (%rbp,%rsi,8), %xmm2    # p[j]
    vmulsd  %xmm0, %xmm2, %xmm3     # A*p
    vaddsd  %xmm6, %xmm3, %xmm6     # q_tail += A*p

    vmovsd  (%r15,%rsi,8), %xmm2    # s[j]
    vmulsd  %xmm0, %xmm5, %xmm3     # A*r[i]
    vaddsd  %xmm2, %xmm3, %xmm3     # s + A*r[i]
    vmovsd  %xmm3, (%r15,%rsi,8)

    inc     %rsi
    dec     %rdx
    jnz     row_tail_loop

row_reduce:
    # Combine vector accumulator and scalar tail for q[i]
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm1, %xmm2, %xmm1     # low + high 128-bit parts
    vhaddpd %xmm1, %xmm1, %xmm1     # horizontal add
    vaddsd  %xmm6, %xmm1, %xmm1     # add tail
    vmovsd  %xmm1, (%rbx,%rdi,8)    # q[i] = result

    inc     %rdi
    jmp     row_loop

done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
