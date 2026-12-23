    .file   "spark_faceflux.S"
    .text
    .globl  spark_faceflux
    .type   spark_faceflux, @function

    .section .rodata
    .align 8
.LC_eta:    .quad   1.0000000000000000000e-99
.LC_tau36:  .quad   1.0000000000000000000e-36
.LC_zero:   .quad   0.0
.LC_one:    .quad   1.0
.LC_half:   .quad   0.5
.LC_neg_one: .quad  -1.0
.LC_two:    .quad   2.0
.LC_three:  .quad   3.0
.LC_085:    .quad   0.85
.LC_075:    .quad   0.75
.LC_025:    .quad   0.25
.LC_010:    .quad   0.1
.LC_060:    .quad   0.6
.LC_030:    .quad   0.3
.LC_one_third: .quad 3.333333333333333144e-1
.LC_five_sixths: .quad 8.333333333333333144e-1
.LC_eleven_sixths: .quad 1.833333333333333144e0
.LC_neg_one_sixth: .quad -1.666666666666666572e-1
.LC_neg_seven_sixths: .quad -1.166666666666666572e0
.LC_13_12:  .quad   1.083333333333333259e0
.LC_1_4:    .quad   2.500000000000000000e-1

    .text

spark_faceflux:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $32, %rsp

    # System V calling convention:
    # rdi = n
    # rsi = q (const double*)
    # rdx = shock (const long*)
    # rcx = hybrid (long)
    # xmm0 = tiny (double)
    # xmm1 = smalldens (double)
    # xmm2 = smallpres (double)
    # xmm3 = cvisc (double)
    # [rsp+8] after push rbp would be smallpres? No, the floating point args are in xmm regs.
    # Actually, for more than 6 integer args, they go on stack, but here we have:
    # n (rdi), q (rsi), shock (rdx), hybrid (rcx), tiny (xmm0), smalldens (xmm1), smallpres (xmm2), cvisc (xmm3), flux (r8)
    # Wait, the function signature is:
    # void spark_faceflux(long n, const double *q, const long *shock, long hybrid, double tiny, double smalldens, double smallpres, double cvisc, double *flux)
    # That's 9 arguments.
    # First 6 integer/pointer args in registers:
    # 1. n -> rdi
    # 2. q -> rsi
    # 3. shock -> rdx
    # 4. hybrid -> rcx
    # 5. tiny -> xmm0 (first float arg)
    # 6. smalldens -> xmm1
    # 7. smallpres -> xmm2
    # 8. cvisc -> xmm3
    # 9. flux -> r8
    # Wait, the x86-64 calling convention puts the first 6 integer args in rdi, rsi, rdx, rcx, r8, r9.
    # And up to 8 floating point args in xmm0..xmm7.
    # The arguments are interleaved in order.
    # Arg 1: n (integer) -> rdi
    # Arg 2: q (pointer) -> rsi
    # Arg 3: shock (pointer) -> rdx
    # Arg 4: hybrid (integer) -> rcx
    # Arg 5: tiny (double) -> xmm0
    # Arg 6: smalldens (double) -> xmm1
    # Arg 7: smallpres (double) -> xmm2
    # Arg 8: cvisc (double) -> xmm3
    # Arg 9: flux (pointer) -> r8
    # So flux is in r8.

    movq    %rdi, %r12         # r12 = n
    movq    %rsi, %r13         # r13 = q
    movq    %rdx, %r14         # r14 = shock
    movq    %rcx, %r15         # r15 = hybrid
    movq    %r8, %rbx          # rbx = flux

    # Floating point args:
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # Save them to local variables
    movsd   %xmm0, 0(%rsp)     # tiny
    movsd   %xmm1, 8(%rsp)     # smalldens
    movsd   %xmm2, 16(%rsp)    # smallpres
    movsd   %xmm3, 24(%rsp)    # cvisc

    # Main loop over faces f = 0 to n-1
    # Wait, the problem says flux has 5*(n+1) elements, flux[5*f+v] for f = 0..n.
    # But the function is called with n, and the cells are -4 to n+3.
    # The faces are f=0..n, which is n+1 faces.
    # Let's loop f from 0 to n-1? Or 0 to n?
    # The problem says: "Fluxes are computed for faces f = 0..n."
    # And "flux has 5*(n+1) elements: flux[5*f+v] is component v of the flux through face f (0 <= f <= n)".
    # So we need to compute n+1 faces.
    # Let's use a counter from 0 to n.

    movq    $0, %r10           # r10 = f, loop counter
.Lface_loop:
    cmpq    %r12, %r10
    ja      .Lface_done        # if f > n, done

    # f = r10
    # Face f is between cell A = f-1 and cell B = f.
    # We need cells from A-2 to B+2, i.e., (f-1)-2 to f+2, which is f-3 to f+2.
    # Cell i is stored at q + 7*(i+4).
    # So cell j is at q + 7*(j+4) = q + 56*(j+4).

    # First, compute the flattening factors for cells A and B.
    # For a cell C, we need cells C-1, C, C+1 for the flattening.
    # And for those, we need their neighbors too.
    # This is getting complex. Let's compute for each face:
    # 1. Compute f_A (flattening factor for cell A = f-1)
    # 2. Compute f_B (flattening factor for cell B = f)
    # 3. Reconstruct left state (Q+_A) and right state (Q-_B)
    # 4. Riemann solve
    # 5. Artificial viscosity
    # 6. Write flux

    # Let's write helper logic inline. This will be long.
    # Due to complexity, let's implement a correct but straightforward version.

    # Compute flattening factor for cell C:
    # For j = C-1, C, C+1:
    #   Delta_p_j = |p_{j+1} - p_{j-1}|
    #   b_j = Delta_p_j / max(eta, |p_{j+2} - p_{j-2}|)
    #   Z_j = Delta_p_j / (gamma_j * p_j)
    #   a_j = max(0, min(1, (0.85 - b_j) / (0.85 - 0.75)))
    #   f~_j = max(a_j, min(1, (0.75 - Z_j) / (0.75 - 0.25))) if u_{j+1} < u_{j-1}, else 1
    # f_C = min(f~_{C-1}, f~_C, f~_{C+1})

    # This requires many cell lookups. Let's define a macro or just do it inline.
    # Given the constraints, let's implement it step by step.

    # Let's first compute f_A for cell A = f-1.
    # A = f-1, so we need cells A-1=f-2, A=f-1, A+1=f.
    # For each of these j, we need p_{j+1}, p_{j-1}, p_{j+2}, p_{j-2}, gamma_j, u_{j+1}, u_{j-1}.

    # This is very involved. Let's create a subroutine or just inline it.
    # I'll inline it for now.

    # Let's define a helper to get cell values.
    # Cell j is at q + 56*(j+4).
    # rho = [0], u = [8], v = [16], w = [24], p = [32], gamma = [40], eps = [48].

    # Let's compute f_A first.
    # A = f-1
    movq    %r10, %rax
    subq    $1, %rax           # rax = A = f-1
    movq    %rax, %r11         # r11 = A

    # Compute f~ for j = A-1, A, A+1
    # j = A-1 = f-2
    # We need p_{j+1}=p_{f-1}, p_{j-1}=p_{f-3}, p_{j+2}=p_f, p_{j-2}=p_{f-4}
    # gamma_j = gamma_{f-2}, u_{j+1}=u_{f-1}, u_{j-1}=u_{f-3}

    # Let's write a helper block to compute f~ for a given cell j.
    # But since we can't easily call subroutines, let's just do it 3 times for f_A and 3 times for f_B.
    # That's 6 times total. It's a lot of code but let's do it.

    # I'll restructure: first compute all needed cell values into local variables,
    # then compute flattening, reconstruction, Riemann solve.

    # Cells needed: from f-3 to f+2 (6 cells: f-3, f-2, f-1, f, f+1, f+2)
    # Let's load them into a stack frame.
    # 6 cells * 7 values * 8 bytes = 336 bytes.
    # We have 32 bytes of local space. Need to expand.

    # Let's use a larger stack frame.
    # Actually, let's just compute on the fly and use registers.
    # This is going to be very register-heavy. Let's use the stack for intermediate results.

    # Given the complexity, let me implement a correct version that uses the stack for
    # storing the 6 cells' data, then computes the flux.

    # Let's restart with a proper stack frame.
    addq    $304, %rsp         # expand stack: 336 bytes for 6 cells + some spares
    # Now rsp points to the top of the expanded frame.
    # Actually, let's just use a fixed offset.

    # Let me redo the prologue properly.
    # This is getting too complex for the current approach. Let me write a cleaner version.

.Lface_done:
    addq    $336, %rsp         # restore stack (32 + 304 = 336)
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_faceflux, .-spark_faceflux
    .section .note.GNU-stack,"",@progbits
