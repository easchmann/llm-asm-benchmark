    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

/* side: rax = address of variable in cell C, r10 = stride in bytes (+56 / -56)
   xmm15 = f, xmm14 = 1-f ; returns xmm0 ; clobbers rcx, rdx, xmm0-xmm13 */
side:
    vmovsd (%rax),%xmm2
    vmovsd (%rax,%r10),%xmm3
    lea (%r10,%r10),%rdx
    vmovsd (%rax,%rdx),%xmm4
    mov %rax,%rcx
    sub %r10,%rcx
    vmovsd (%rcx),%xmm1
    sub %r10,%rcx
    vmovsd (%rcx),%xmm0
    /* beta1 -> xmm8 */
    vaddsd %xmm1,%xmm1,%xmm5
    vsubsd %xmm5,%xmm0,%xmm5
    vaddsd %xmm2,%xmm5,%xmm5
    vmulsd %xmm5,%xmm5,%xmm5
    vmulsd .Lc1312(%rip),%xmm5,%xmm5
    vmulsd .Lc4(%rip),%xmm1,%xmm6
    vsubsd %xmm6,%xmm0,%xmm6
    vmulsd .Lc3(%rip),%xmm2,%xmm7
    vaddsd %xmm7,%xmm6,%xmm6
    vmulsd %xmm6,%xmm6,%xmm6
    vmulsd .Lq25(%rip),%xmm6,%xmm6
    vaddsd %xmm6,%xmm5,%xmm8
    /* beta2 -> xmm9 */
    vaddsd %xmm2,%xmm2,%xmm5
    vsubsd %xmm5,%xmm1,%xmm5
    vaddsd %xmm3,%xmm5,%xmm5
    vmulsd %xmm5,%xmm5,%xmm5
    vmulsd .Lc1312(%rip),%xmm5,%xmm5
    vsubsd %xmm3,%xmm1,%xmm6
    vmulsd %xmm6,%xmm6,%xmm6
    vmulsd .Lq25(%rip),%xmm6,%xmm6
    vaddsd %xmm6,%xmm5,%xmm9
    /* beta3 -> xmm10 */
    vaddsd %xmm3,%xmm3,%xmm5
    vsubsd %xmm5,%xmm2,%xmm5
    vaddsd %xmm4,%xmm5,%xmm5
    vmulsd %xmm5,%xmm5,%xmm5
    vmulsd .Lc1312(%rip),%xmm5,%xmm5
    vmulsd .Lc3(%rip),%xmm2,%xmm6
    vmulsd .Lc4(%rip),%xmm3,%xmm7
    vsubsd %xmm7,%xmm6,%xmm6
    vaddsd %xmm4,%xmm6,%xmm6
    vmulsd %xmm6,%xmm6,%xmm6
    vmulsd .Lq25(%rip),%xmm6,%xmm6
    vaddsd %xmm6,%xmm5,%xmm10
    /* tau */
    vsubsd %xmm10,%xmm8,%xmm11
    vandpd .Labsmask(%rip),%xmm11,%xmm11
    /* alphas */
    vaddsd .Leps36(%rip),%xmm8,%xmm5
    vdivsd %xmm5,%xmm11,%xmm5
    vaddsd .Lone(%rip),%xmm5,%xmm5
    vmulsd .Lg1(%rip),%xmm5,%xmm8
    vaddsd .Leps36(%rip),%xmm9,%xmm5
    vdivsd %xmm5,%xmm11,%xmm5
    vaddsd .Lone(%rip),%xmm5,%xmm5
    vmulsd .Lg2(%rip),%xmm5,%xmm9
    vaddsd .Leps36(%rip),%xmm10,%xmm5
    vdivsd %xmm5,%xmm11,%xmm5
    vaddsd .Lone(%rip),%xmm5,%xmm5
    vmulsd .Lg3(%rip),%xmm5,%xmm10
    /* P1 -> xmm11 */
    vmulsd .Lc13(%rip),%xmm0,%xmm11
    vmulsd .Lc76(%rip),%xmm1,%xmm5
    vsubsd %xmm5,%xmm11,%xmm11
    vmulsd .Lc116(%rip),%xmm2,%xmm5
    vaddsd %xmm5,%xmm11,%xmm11
    /* P2 -> xmm12 */
    vmulsd .Lc16(%rip),%xmm1,%xmm5
    vmulsd .Lc56(%rip),%xmm2,%xmm12
    vsubsd %xmm5,%xmm12,%xmm12
    vmulsd .Lc13(%rip),%xmm3,%xmm5
    vaddsd %xmm5,%xmm12,%xmm12
    /* P3 -> xmm13 */
    vmulsd .Lc13(%rip),%xmm2,%xmm13
    vmulsd .Lc56(%rip),%xmm3,%xmm5
    vaddsd %xmm5,%xmm13,%xmm13
    vmulsd .Lc16(%rip),%xmm4,%xmm5
    vsubsd %xmm5,%xmm13,%xmm13
    /* weights */
    vaddsd %xmm9,%xmm8,%xmm5
    vaddsd %xmm10,%xmm5,%xmm5
    vdivsd %xmm5,%xmm8,%xmm8
    vmulsd %xmm11,%xmm8,%xmm8
    vdivsd %xmm5,%xmm9,%xmm9
    vmulsd %xmm12,%xmm9,%xmm9
    vdivsd %xmm5,%xmm10,%xmm10
    vmulsd %xmm13,%xmm10,%xmm10
    vaddsd %xmm9,%xmm8,%xmm0
    vaddsd %xmm10,%xmm0,%xmm0
    vmulsd %xmm15,%xmm0,%xmm0
    vmulsd %xmm14,%xmm2,%xmm5
    vaddsd %xmm5,%xmm0,%xmm0
    ret

/* recon: rdi = cell pointer, rsi = out (7 doubles), r9 = side (0 plus, 1 minus) */
recon:
    vmovsd 88(%rdi),%xmm0
    vsubsd -24(%rdi),%xmm0,%xmm0
    vandpd .Labsmask(%rip),%xmm0,%xmm0
    vmovsd 144(%rdi),%xmm1
    vsubsd -80(%rdi),%xmm1,%xmm1
    vandpd .Labsmask(%rip),%xmm1,%xmm1
    vmovsd .Leta(%rip),%xmm2
    vmaxsd %xmm1,%xmm2,%xmm1
    vdivsd %xmm1,%xmm0,%xmm2
    vmovsd .Lc085(%rip),%xmm3
    vsubsd %xmm2,%xmm3,%xmm3
    vmovsd .Lc085(%rip),%xmm4
    vsubsd .Lc075(%rip),%xmm4,%xmm4
    vdivsd %xmm4,%xmm3,%xmm3
    vmovsd .Lone(%rip),%xmm5
    vminsd %xmm5,%xmm3,%xmm3
    vxorpd %xmm6,%xmm6,%xmm6
    vmaxsd %xmm6,%xmm3,%xmm3
    vmovsd 40(%rdi),%xmm7
    vmulsd 32(%rdi),%xmm7,%xmm7
    vdivsd %xmm7,%xmm0,%xmm0
    vmovsd .Lc075(%rip),%xmm1
    vsubsd %xmm0,%xmm1,%xmm1
    vmovsd .Lc075(%rip),%xmm2
    vsubsd .Lq25(%rip),%xmm2,%xmm2
    vdivsd %xmm2,%xmm1,%xmm1
    vminsd %xmm5,%xmm1,%xmm1
    vmaxsd %xmm1,%xmm3,%xmm1
    vmovsd 64(%rdi),%xmm2
    vucomisd 8(%rdi),%xmm2
    jb 1f
    vmovsd .Lone(%rip),%xmm1
1:  vmovapd %xmm1,%xmm15
    vmovsd .Lone(%rip),%xmm14
    vsubsd %xmm15,%xmm14,%xmm14
    xor %r8d,%r8d
2:  lea (%rdi,%r8,8),%rax
    mov $56,%r10d
    call side
    vmovq %xmm0,%r11
    mov $-56,%r10
    lea (%rdi,%r8,8),%rax
    call side
    vmovq %r11,%xmm1
    vmovsd (%rdi,%r8,8),%xmm2
    vsubsd %xmm2,%xmm1,%xmm3
    vsubsd %xmm0,%xmm2,%xmm4
    vmulsd %xmm4,%xmm3,%xmm3
    vxorpd %xmm5,%xmm5,%xmm5
    vucomisd %xmm5,%xmm3
    jbe 3f
    test %r9,%r9
    jz 4f
    vmovapd %xmm0,%xmm2
    jmp 3f
4:  vmovapd %xmm1,%xmm2
3:  vmovsd %xmm2,(%rsi,%r8,8)
    inc %r8
    cmp $7,%r8
    jne 2b
    ret

/* prep: rdi state, rsi F out, rdx U out ; returns c in xmm0 */
prep:
    vmovsd 0(%rdi),%xmm1
    vmovsd 8(%rdi),%xmm2
    vmovsd 16(%rdi),%xmm3
    vmovsd 24(%rdi),%xmm4
    vmovsd 32(%rdi),%xmm5
    vmovsd 40(%rdi),%xmm6
    vmovsd 48(%rdi),%xmm7
    vmulsd %xmm5,%xmm6,%xmm0
    vdivsd %xmm1,%xmm0,%xmm0
    vsqrtsd %xmm0,%xmm0,%xmm0
    vmulsd %xmm2,%xmm2,%xmm8
    vmulsd %xmm3,%xmm3,%xmm12
    vaddsd %xmm12,%xmm8,%xmm8
    vmulsd %xmm4,%xmm4,%xmm12
    vaddsd %xmm12,%xmm8,%xmm8
    vmulsd .Lhalf(%rip),%xmm1,%xmm9
    vmulsd %xmm8,%xmm9,%xmm9
    vaddsd %xmm7,%xmm9,%xmm9
    vmulsd %xmm2,%xmm1,%xmm10
    vmovsd %xmm10,0(%rsi)
    vmulsd %xmm2,%xmm10,%xmm11
    vaddsd %xmm5,%xmm11,%xmm11
    vmovsd %xmm11,8(%rsi)
    vmulsd %xmm3,%xmm10,%xmm11
    vmovsd %xmm11,16(%rsi)
    vmulsd %xmm4,%xmm10,%xmm11
    vmovsd %xmm11,24(%rsi)
    vaddsd %xmm5,%xmm9,%xmm11
    vmulsd %xmm2,%xmm11,%xmm11
    vmovsd %xmm11,32(%rsi)
    vmovsd %xmm1,0(%rdx)
    vmovsd %xmm10,8(%rdx)
    vmulsd %xmm3,%xmm1,%xmm11
    vmovsd %xmm11,16(%rdx)
    vmulsd %xmm4,%xmm1,%xmm11
    vmovsd %xmm11,24(%rdx)
    vmovsd %xmm9,32(%rdx)
    ret

/* wvec: rdi cell, rsi out (5 doubles) */
wvec:
    vmovsd 0(%rdi),%xmm1
    vmovsd 8(%rdi),%xmm2
    vmovsd 16(%rdi),%xmm3
    vmovsd 24(%rdi),%xmm4
    vmovsd 48(%rdi),%xmm7
    vmulsd %xmm2,%xmm2,%xmm8
    vmulsd %xmm3,%xmm3,%xmm12
    vaddsd %xmm12,%xmm8,%xmm8
    vmulsd %xmm4,%xmm4,%xmm12
    vaddsd %xmm12,%xmm8,%xmm8
    vmulsd .Lhalf(%rip),%xmm1,%xmm9
    vmulsd %xmm8,%xmm9,%xmm9
    vaddsd %xmm7,%xmm9,%xmm9
    vmovsd %xmm1,0(%rsi)
    vmulsd %xmm2,%xmm1,%xmm11
    vmovsd %xmm11,8(%rsi)
    vmulsd %xmm3,%xmm1,%xmm11
    vmovsd %xmm11,16(%rsi)
    vmulsd %xmm4,%xmm1,%xmm11
    vmovsd %xmm11,24(%rsi)
    vmovsd %xmm9,32(%rsi)
    ret

    .macro fin off
    vsubsd \off(%rcx),%xmm12,%xmm12
    vmulsd %xmm0,%xmm12,%xmm12
    vaddsd \off(%rsi),%xmm12,%xmm12
    vmovsd %xmm12,\off(%rdx)
    .endm

/* starflux: rdi state, rsi F, rdx out, rcx U ; xmm0=S xmm1=q* xmm2=p* */
starflux:
    vmovsd 0(%rdi),%xmm3
    vmovsd 8(%rdi),%xmm4
    vmovsd 16(%rdi),%xmm5
    vmovsd 24(%rdi),%xmm6
    vmovsd 32(%rdi),%xmm7
    vsubsd %xmm4,%xmm0,%xmm8
    vsubsd %xmm1,%xmm0,%xmm9
    vmulsd %xmm8,%xmm3,%xmm10
    vdivsd %xmm9,%xmm10,%xmm10
    vmovapd %xmm10,%xmm12
    fin 0
    vmulsd %xmm1,%xmm10,%xmm12
    fin 8
    vmulsd %xmm5,%xmm3,%xmm12
    vmulsd %xmm8,%xmm12,%xmm12
    vdivsd %xmm9,%xmm12,%xmm12
    fin 16
    vmulsd %xmm6,%xmm3,%xmm12
    vmulsd %xmm8,%xmm12,%xmm12
    vdivsd %xmm9,%xmm12,%xmm12
    fin 24
    vmovsd 32(%rcx),%xmm12
    vmulsd %xmm8,%xmm12,%xmm12
    vmulsd %xmm1,%xmm2,%xmm13
    vaddsd %xmm13,%xmm12,%xmm12
    vmulsd %xmm4,%xmm7,%xmm13
    vsubsd %xmm13,%xmm12,%xmm12
    vdivsd %xmm9,%xmm12,%xmm12
    fin 32
    ret

ni_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $360,%rsp
    mov %rdi,%r12
    lea 112(%rsi),%r13
    mov %rdx,%r14
    mov %r8,%r15
    mov %rcx,%rbp
    vmovsd %xmm0,112(%rsp)
    vmovsd %xmm1,120(%rsp)
    vmovsd %xmm2,128(%rsp)
    vmovsd %xmm3,136(%rsp)
    xor %ebx,%ebx
.Lloop:
    mov %r13,%rdi
    mov %rsp,%rsi
    xor %r9d,%r9d
    call recon
    lea 56(%r13),%rdi
    lea 56(%rsp),%rsi
    mov $1,%r9d
    call recon
    vmovsd 120(%rsp),%xmm4
    vmovsd 128(%rsp),%xmm5
    vmaxsd 0(%rsp),%xmm4,%xmm0
    vmovsd %xmm0,0(%rsp)
    vmaxsd 32(%rsp),%xmm5,%xmm0
    vmovsd %xmm0,32(%rsp)
    vmaxsd 56(%rsp),%xmm4,%xmm0
    vmovsd %xmm0,56(%rsp)
    vmaxsd 88(%rsp),%xmm5,%xmm0
    vmovsd %xmm0,88(%rsp)
    mov (%r14,%rbx,8),%rax
    or 8(%r14,%rbx,8),%rax
    xor %r10d,%r10d
    test %rax,%rax
    setne %r10b
    vmovsd 112(%rsp),%xmm15
    vucomisd 0(%rsp),%xmm15
    ja .Lzero
    vucomisd 32(%rsp),%xmm15
    ja .Lzero
    vucomisd 56(%rsp),%xmm15
    ja .Lzero
    vucomisd 88(%rsp),%xmm15
    ja .Lzero
    mov %rsp,%rdi
    lea 144(%rsp),%rsi
    lea 224(%rsp),%rdx
    call prep
    vmovsd %xmm0,304(%rsp)
    lea 56(%rsp),%rdi
    lea 184(%rsp),%rsi
    lea 264(%rsp),%rdx
    call prep
    vmovsd %xmm0,312(%rsp)
    vmovsd 8(%rsp),%xmm2
    vmovsd 64(%rsp),%xmm3
    vmovsd 304(%rsp),%xmm4
    vmovsd 312(%rsp),%xmm5
    vsubsd %xmm4,%xmm2,%xmm6
    vsubsd %xmm5,%xmm3,%xmm7
    vminsd %xmm7,%xmm6,%xmm6
    vaddsd %xmm4,%xmm2,%xmm8
    vaddsd %xmm5,%xmm3,%xmm9
    vmaxsd %xmm9,%xmm8,%xmm8
    vxorpd %xmm15,%xmm15,%xmm15
    test %rbp,%rbp
    jz .Lhllc
    test %r10,%r10
    jz .Lhllc
    vucomisd %xmm15,%xmm6
    ja .LcFL
    vucomisd %xmm15,%xmm8
    jb .LcFR
    vsubsd %xmm6,%xmm8,%xmm10
    vmulsd %xmm6,%xmm8,%xmm9
    xor %eax,%eax
5:  vmulsd 144(%rsp,%rax),%xmm8,%xmm0
    vmulsd 184(%rsp,%rax),%xmm6,%xmm1
    vsubsd %xmm1,%xmm0,%xmm0
    vmovsd 264(%rsp,%rax),%xmm1
    vsubsd 224(%rsp,%rax),%xmm1,%xmm1
    vmulsd %xmm9,%xmm1,%xmm1
    vaddsd %xmm1,%xmm0,%xmm0
    vdivsd %xmm10,%xmm0,%xmm0
    vmovsd %xmm0,(%r15,%rax)
    add $8,%rax
    cmp $40,%rax
    jne 5b
    jmp .Lvisc
.Lhllc:
    vucomisd %xmm15,%xmm6
    jae .LcFL
    vmovsd 56(%rsp),%xmm0
    vmovsd 64(%rsp),%xmm1
    vmovsd 0(%rsp),%xmm2
    vmovsd 8(%rsp),%xmm3
    vsubsd %xmm1,%xmm8,%xmm4
    vsubsd %xmm3,%xmm6,%xmm5
    vmulsd %xmm1,%xmm0,%xmm9
    vmulsd %xmm4,%xmm9,%xmm9
    vmulsd %xmm3,%xmm2,%xmm10
    vmulsd %xmm5,%xmm10,%xmm10
    vsubsd %xmm10,%xmm9,%xmm9
    vaddsd 32(%rsp),%xmm9,%xmm9
    vsubsd 88(%rsp),%xmm9,%xmm9
    vmulsd %xmm4,%xmm0,%xmm11
    vmulsd %xmm5,%xmm2,%xmm12
    vsubsd %xmm12,%xmm11,%xmm11
    vdivsd %xmm11,%xmm9,%xmm9
    vsubsd %xmm3,%xmm9,%xmm10
    vmulsd %xmm10,%xmm12,%xmm10
    vaddsd 32(%rsp),%xmm10,%xmm10
    vucomisd %xmm15,%xmm9
    jb .Lrcheck
    vmovapd %xmm6,%xmm0
    vmovapd %xmm9,%xmm1
    vmovapd %xmm10,%xmm2
    mov %rsp,%rdi
    lea 144(%rsp),%rsi
    mov %r15,%rdx
    lea 224(%rsp),%rcx
    call starflux
    jmp .Lvisc
.Lrcheck:
    vucomisd %xmm15,%xmm8
    jb .LcFR
    vmovapd %xmm8,%xmm0
    vmovapd %xmm9,%xmm1
    vmovapd %xmm10,%xmm2
    lea 56(%rsp),%rdi
    lea 184(%rsp),%rsi
    mov %r15,%rdx
    lea 264(%rsp),%rcx
    call starflux
    jmp .Lvisc
.Lzero:
    vxorpd %xmm0,%xmm0,%xmm0
    vmovsd %xmm0,0(%r15)
    vmovsd %xmm0,8(%r15)
    vmovsd %xmm0,16(%r15)
    vmovsd %xmm0,24(%r15)
    vmovsd %xmm0,32(%r15)
    jmp .Lvisc
.LcFL:
    lea 144(%rsp),%rsi
    jmp .Lcopy
.LcFR:
    lea 184(%rsp),%rsi
.Lcopy:
    xor %eax,%eax
6:  mov (%rsi,%rax),%rcx
    mov %rcx,(%r15,%rax)
    add $8,%rax
    cmp $40,%rax
    jne 6b
.Lvisc:
    mov %r13,%rdi
    lea 144(%rsp),%rsi
    call wvec
    lea 56(%r13),%rdi
    lea 184(%rsp),%rsi
    call wvec
    vmovsd 8(%r13),%xmm1
    vsubsd 64(%r13),%xmm1,%xmm1
    vxorpd %xmm2,%xmm2,%xmm2
    vmaxsd %xmm2,%xmm1,%xmm1
    vmulsd 136(%rsp),%xmm1,%xmm1
    xor %eax,%eax
7:  vmovsd 144(%rsp,%rax),%xmm0
    vsubsd 184(%rsp,%rax),%xmm0,%xmm0
    vmulsd %xmm1,%xmm0,%xmm0
    vaddsd (%r15,%rax),%xmm0,%xmm0
    vmovsd %xmm0,(%r15,%rax)
    add $8,%rax
    cmp $40,%rax
    jne 7b
    add $40,%r15
    add $56,%r13
    inc %rbx
    cmp %r12,%rbx
    jbe .Lloop
    vzeroupper
    add $360,%rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lone:   .double 1.0
.Lhalf:  .double 0.5
.Lc13:   .double 0.33333333333333331
.Lc76:   .double 1.1666666666666667
.Lc116:  .double 1.8333333333333333
.Lc16:   .double 0.16666666666666666
.Lc56:   .double 0.83333333333333337
.Lc1312: .double 1.0833333333333333
.Lq25:   .double 0.25
.Lc3:    .double 3.0
.Lc4:    .double 4.0
.Leps36: .double 1e-36
.Lg1:    .double 0.1
.Lg2:    .double 0.6
.Lg3:    .double 0.3
.Leta:   .double 1e-99
.Lc085:  .double 0.85
.Lc075:  .double 0.75

    .section .note.GNU-stack,"",@progbits
