    .text
    .globl  cg
    .type   cg, @function

cg:
    # Arguments:
    #   rdi = nx, rsi = ny, rdx = nz, rcx = iters
    #   r8  = b, r9  = x
    #   stack + 8 = work   (since return address is on top)

    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp              # alignment, and store locals

    # Work pointer: at [rbp+16]
    mov     16(%rbp), %r10         # r10 = work

    # Compute n = nx*ny*nz
    mov     %rdi, %rax
    imul    %rsi, %rax
    imul    %rdx, %rax
    mov     %rax, -32(%rbp)        # store n

    # Save pointers and sizes for later
    mov     %rdi, -40(%rbp)        # nx
    mov     %rsi, -48(%rbp)        # ny
    mov     %rdx, -56(%rbp)        # nz
    mov     %r8, -64(%rbp)         # b
    mov     %r9, -72(%rbp)         # x

    # r = work
    mov     %r10, %r11
    # p = work + n
    mov     %r10, %r12
    add     %rax, %r12
    # q = work + 2n
    lea     (%r10,%rax,2), %r13

    # Save iters in rbx
    mov     %rcx, %rbx

    # -----------------------------------------------------------------
    # 1) apply(nx,ny,nz, x, q)
    mov     -40(%rbp), %rdi
    mov     -48(%rbp), %rsi
    mov     -56(%rbp), %rdx
    mov     -72(%rbp), %rcx       # u = x
    mov     %r13, %r8             # v = q
    call    apply_internal

    # 2) r[i] = b[i] - q[i]; p[i] = r[i]
    mov     -64(%rbp), %r14       # b
    mov     -72(%rbp), %r15       # x (not needed here except maybe)
    mov     -32(%rbp), %rax       # n
    xor     %ecx, %ecx
init_loop:
    cmp     %rax, %rcx
    jge     init_done
    vmovsd  (%r14,%rcx,8), %xmm0
    vmovsd  (%r13,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx,8)   # r[i]
    vmovsd  %xmm0, (%r12,%rcx,8)   # p[i]
    inc     %rcx
    jmp     init_loop
init_done:

    # 3) rr = dot(n, r, r)
    mov     %r11, %rsi
    mov     %r11, %rdx
    mov     %rax, %rdi
    call    dot_internal
    vmovsd  %xmm0, -24(%rbp)       # rr

    # if iters == 0, skip loop
    test    %rbx, %rbx
    jz      end_cg

    # -----------------------------------------------------------------
cg_loop:
    # apply(nx,ny,nz, p, q)
    mov     -40(%rbp), %rdi
    mov     -48(%rbp), %rsi
    mov     -56(%rbp), %rdx
    mov     %r12, %rcx            # u=p
    mov     %r13, %r8             # v=q
    call    apply_internal

    # alpha = rr / dot(n, p, q)
    mov     %r12, %rsi
    mov     %r13, %rdx
    mov     -32(%rbp), %rdi
    call    dot_internal        # returns in xmm0
    vmovsd  -24(%rbp), %xmm1      # rr
    vdivsd  %xmm0, %xmm1, %xmm0   # alpha = rr / dot
    vmovsd  %xmm0, -16(%rbp)      # store alpha

    # loop: x[i] += alpha*p[i]; r[i] -= alpha*q[i]
    mov     -32(%rbp), %rax       # n
    xor     %ecx, %ecx
update1:
    cmp     %rax, %rcx
    jge     update1_done
    vmovsd  -16(%rbp), %xmm0
    vmovsd  (%r12,%rcx,8), %xmm1
    vmovsd  -72(%rbp), %r15
    vmovsd  (%r15,%rcx,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, (%r15,%rcx,8)

    vmovsd  (%r13,%rcx,8), %xmm1
    vmovsd  (%r11,%rcx,8), %xmm2
    vfnmadd231sd %xmm0, %xmm1, %xmm2  # r = r - alpha*q
    vmovsd  %xmm2, (%r11,%rcx,8)
    inc     %rcx
    jmp     update1
update1_done:

    # rr_new = dot(n, r, r)
    mov     %r11, %rsi
    mov     %r11, %rdx
    mov     -32(%rbp), %rdi
    call    dot_internal
    vmovsd  %xmm0, -8(%rbp)        # rr_new

    # beta = rr_new / rr
    vmovsd  -24(%rbp), %xmm1       # rr
    vdivsd  %xmm1, %xmm0, %xmm0    # beta
    vmovsd  %xmm0, -16(%rbp)       # store beta (temp)

    # update rr = rr_new
    vmovsd  -8(%rbp), %xmm0
    vmovsd  %xmm0, -24(%rbp)

    # p[i] = r[i] + beta*p[i]
    mov     -32(%rbp), %rax
    xor     %ecx, %ecx
update2:
    cmp     %rax, %rcx
    jge     update2_done
    vmovsd  -16(%rbp), %xmm0       # beta
    vmovsd  (%r12,%rcx,8), %xmm1
    vfmadd231sd %xmm0, %xmm1, %xmm1   # tmp = beta*p[i]
    vmovsd  (%r11,%rcx,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rcx,8)
    inc     %rcx
    jmp     update2
update2_done:

    dec     %rbx
    jnz     cg_loop

end_cg:
    # return rr
    vmovsd  -24(%rbp), %xmm0

    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   cg, .-cg

# ---------------------------------------------------------------------
# apply_internal(nx, ny, nz, u, v)  -- rdi,rsi,rdx,rcx,r8
# (No call to other functions, pure helper)
apply_internal:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Store dims
    mov     %rdi, -24(%rbp)   # nx
    mov     %rsi, -32(%rbp)   # ny
    mov     %rdx, -40(%rbp)   # nz

    # Precompute ny*nz for strides
    mov     %rsi, %rax
    imul    %rdx, %rax
    mov     %rax, -48(%rbp)   # ynz

    # Loop i,j,k
    xor     %r14, %r14        # i
loop_i:
    mov     -24(%rbp), %rax
    cmp     %rax, %r14
    jge     done_apply

    xor     %r15, %r15        # j
loop_j:
    mov     -32(%rbp), %rax
    cmp     %rax, %r15
    jge     next_i

    xor     %r12, %r12        # k
loop_k:
    mov     -40(%rbp), %rax
    cmp     %rax, %r12
    jge     next_j

    # compute c = (i*ny + j)*nz + k
    mov     %r14, %rax
    imul    -32(%rbp), %rax
    add     %r15, %rax
    imul    -40(%rbp), %rax
    add     %r12, %rax
    mov     %rax, -56(%rbp)   # c

    # s = 6*u[c]
    mov     (%rcx,%rax,8), %xmm0
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0      # 6*u[c]

    # if i>0  s -= u[c - ny*nz]
    mov     -48(%rbp), %rax
    mov     -56(%rbp), %rdx
    cmp     $0, %r14
    jle     no_left
    sub     %rax, %rdx
    vmovsd  (%rcx,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
no_left:
    # if i<nx-1 s -= u[c+ynz]
    mov     -24(%rbp), %rax
    dec     %rax
    cmp     %rax, %r14
    jge     no_right
    mov     -56(%rbp), %rdx
    add     -48(%rbp), %rdx
    vmovsd  (%rcx,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
no_right:

    # if j>0 s -= u[c - nz]
    mov     -40(%rbp), %rax    # nz
    mov     -56(%rbp), %rdx
    cmp     $0, %r15
    jle     no_down
    sub     %rax, %rdx
    vmovsd  (%rcx,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
no_down:
    # if j<ny-1 s -= u[c + nz]
    mov     -32(%rbp), %rax
    dec     %rax
    cmp     %rax, %r15
    jge     no_up
    mov     -56(%rbp), %rdx
    add     -40(%rbp), %rdx
    vmovsd  (%rcx,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
no_up:

    # if k>0 s -= u[c-1]
    mov     -56(%rbp), %rdx
    cmp     $0, %r12
    jle     no_bk
    dec     %rdx
    vmovsd  (%rcx,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
no_bk:
    # if k<nz-1 s -= u[c+1]
    mov     -40(%rbp), %rax
    dec     %rax
    cmp     %rax, %r12
    jge     no_fk
    mov     -56(%rbp), %rdx
    inc     %rdx
    vmovsd  (%rcx,%rdx,8), %xmm1
    subsd   %xmm1, %xmm0
no_fk:

    # v[c] = s
    mov     -56(%rbp), %rax
    vmovsd  %xmm0, (%r8,%rax,8)

    inc     %r12
    jmp     loop_k
next_j:
    inc     %r15
    jmp     loop_j
next_i:
    inc     %r14
    jmp     loop_i
done_apply:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# ---------------------------------------------------------------------
# dot_internal(n, a, b)  -- rdi, rsi, rdx
dot_internal:
    xorps   %xmm0, %xmm0
    xor     %rax, %rax
dot_loop:
    cmp     %rdi, %rax
    jge     dot_done
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     dot_loop
dot_done:
    ret

    .section .note.GNU-stack,"",@progbits
