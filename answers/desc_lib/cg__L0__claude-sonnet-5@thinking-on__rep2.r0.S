.section .rodata
.align 8
six_const:
    .double 6.0

.section .text
.globl cg
.type cg,@function

# cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
# nx=rdi, ny=rsi, nz=rdx, iters=rcx, b=r8, x=r9, work=stack(8-off at entry)
cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov 56(%rsp), %r10        # work pointer (7th arg, on stack)

    mov %rdi, %r12             # nx
    mov %rsi, %r13             # ny
    mov %rdx, %r14             # nz

    mov %r12, %r15
    imul %r13, %r15
    imul %r14, %r15             # r15 = n = nx*ny*nz

    mov %r10, %rbp               # rbp = work = r array base
    mov %r9, %rbx                 # rbx = x pointer

    sub $16, %rsp
    mov %rcx, (%rsp)               # iters_left
    mov %r8, 8(%rsp)                 # b pointer saved

    # q = work + 2*n (elements)
    lea (%rbp,%r15,8), %rax
    lea (%rax,%r15,8), %rax          # rax = q

    mov %rbx, %rdi
    mov %rax, %rsi
    call apply_sub                    # q = apply(x)

    mov 8(%rsp), %r8                   # b
    lea (%rbp,%r15,8), %r9                # p
    lea (%r9,%r15,8), %r10                  # q
    xor %rax, %rax
.Linit_loop:
    cmp %r15, %rax
    jge .Linit_done
    movsd (%r8,%rax,8), %xmm0
    movsd (%r10,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rbp,%rax,8)
    movsd %xmm0, (%r9,%rax,8)
    inc %rax
    jmp .Linit_loop
.Linit_done:

    mov %rbp, %rdi
    mov %rbp, %rsi
    call dot_sub
    movapd %xmm0, %xmm2                 # rr

.Louter_loop:
    mov (%rsp), %rax
    cmp $0, %rax
    jle .Louter_done
    dec %rax
    mov %rax, (%rsp)

    lea (%rbp,%r15,8), %rdi
    lea (%rdi,%r15,8), %rsi
    call apply_sub                        # q = apply(p)

    call dot_sub                             # dot(p,q), rdi/rsi preserved by both apply_sub and dot_sub
    movapd %xmm0, %xmm3
    movapd %xmm2, %xmm4
    divsd %xmm3, %xmm4                          # alpha = rr/dot(p,q)

    xor %rax, %rax
.Lupdate_loop:
    cmp %r15, %rax
    jge .Lupdate_done
    movsd (%rdi,%rax,8), %xmm0
    mulsd %xmm4, %xmm0
    movsd (%rbx,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rbx,%rax,8)

    movsd (%rsi,%rax,8), %xmm0
    mulsd %xmm4, %xmm0
    movsd (%rbp,%rax,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rbp,%rax,8)

    inc %rax
    jmp .Lupdate_loop
.Lupdate_done:

    mov %rbp, %rdi
    mov %rbp, %rsi
    call dot_sub
    movapd %xmm0, %xmm5
    divsd %xmm2, %xmm5                     # beta = rr_new/rr_old
    movapd %xmm0, %xmm2                      # rr = rr_new

    lea (%rbp,%r15,8), %r9
    xor %rax, %rax
.Lpupdate_loop:
    cmp %r15, %rax
    jge .Lpupdate_done
    movsd (%r9,%rax,8), %xmm0
    mulsd %xmm5, %xmm0
    movsd (%rbp,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rax,8)
    inc %rax
    jmp .Lpupdate_loop
.Lpupdate_done:

    jmp .Louter_loop
.Louter_done:

    movapd %xmm2, %xmm0

    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

# apply_sub: in %rdi=u, %rsi=v ; uses r12=nx,r13=ny,r14=nz (read only)
# clobbers rax,rdx,r8,r9,r10,r11,xmm0
apply_sub:
    mov %r13, %r11
    imul %r14, %r11                 # r11 = ny*nz
    xor %r8, %r8
.Lapply_i:
    cmp %r12, %r8
    jge .Lapply_i_done
    xor %r9, %r9
.Lapply_j:
    cmp %r13, %r9
    jge .Lapply_j_done

    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    mov %rax, %rdx                     # rdx = c0 (index of (i,j,0))

    xor %r10, %r10
.Lapply_k:
    cmp %r14, %r10
    jge .Lapply_k_done

    movsd (%rdi,%rdx,8), %xmm0
    mulsd six_const(%rip), %xmm0

    test %r8, %r8
    jz .Lskip_lo_i
    mov %rdx, %rax
    sub %r11, %rax
    subsd (%rdi,%rax,8), %xmm0
.Lskip_lo_i:
    mov %r8, %rax
    inc %rax
    cmp %r12, %rax
    jge .Lskip_hi_i
    mov %rdx, %rax
    add %r11, %rax
    subsd (%rdi,%rax,8), %xmm0
.Lskip_hi_i:
    test %r9, %r9
    jz .Lskip_lo_j
    mov %rdx, %rax
    sub %r14, %rax
    subsd (%rdi,%rax,8), %xmm0
.Lskip_lo_j:
    mov %r9, %rax
    inc %rax
    cmp %r13, %rax
    jge .Lskip_hi_j
    mov %rdx, %rax
    add %r14, %rax
    subsd (%rdi,%rax,8), %xmm0
.Lskip_hi_j:
    test %r10, %r10
    jz .Lskip_lo_k
    lea -1(%rdx), %rax
    subsd (%rdi,%rax,8), %xmm0
.Lskip_lo_k:
    mov %r10, %rax
    inc %rax
    cmp %r14, %rax
    jge .Lskip_hi_k
    lea 1(%rdx), %rax
    subsd (%rdi,%rax,8), %xmm0
.Lskip_hi_k:

    movsd %xmm0, (%rsi,%rdx,8)

    inc %r10
    inc %rdx
    jmp .Lapply_k
.Lapply_k_done:
    inc %r9
    jmp .Lapply_j
.Lapply_j_done:
    inc %r8
    jmp .Lapply_i
.Lapply_i_done:
    ret

# dot_sub: in %rdi=a, %rsi=b ; uses r15=n (read only) ; returns sum in %xmm0
# clobbers rax,xmm0,xmm1
dot_sub:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.Ldot_loop:
    cmp %r15, %rax
    jge .Ldot_done
    movsd (%rdi,%rax,8), %xmm1
    mulsd (%rsi,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .Ldot_loop
.Ldot_done:
    ret
